"""Classify collected candidates without writing to Firestore."""

import argparse
import json
from collections import Counter
from datetime import date, datetime
from hashlib import sha256
from pathlib import Path
import re

from qwer_schedule_review import KST, TOUR_TITLE, normalized, title_key


def notification_status(review):
    rows = review["candidates"]
    if review.get("schemaVersion") != 1 or len(rows) > 100:
        raise ValueError("Invalid review notification input")
    fingerprints = {}
    for row in rows:
        key = row["id"]
        reasons = row["reviewReasons"]
        if not re.fullmatch(r"[a-f0-9]{64}", key) or key in fingerprints:
            raise ValueError("Invalid or duplicate candidate ID")
        fingerprint = json.dumps(sorted(set(reasons)), ensure_ascii=False, separators=(",", ":"))
        fingerprints[key] = sha256(fingerprint.encode("utf-8")).hexdigest()
    return {"schemaVersion": 1, "fingerprints": fingerprints}


def corroborated_tour_date(event, row, keys, key, place):
    return (
        TOUR_TITLE.match(row["title"]) and event["day"]
        and abs((date.fromisoformat(event["day"]) - date.fromisoformat(row["localDate"])).days) == 1
        and normalized(event.get("place") or "") == place
        and keys[event["day"], key] == 1
    )


def preview(candidates, public, today):
    keys = Counter((row.get("localDate"), title_key(row["title"])) for row in candidates)
    venues = Counter((row.get("localDate"), normalized(row.get("place") or "")) for row in candidates)
    results = []
    for row in candidates:
        day, title = row.get("localDate"), row["title"]
        place = normalized(row.get("place") or "")
        key = title_key(title)
        reasons = " ".join(row.get("reviewReasons", []))
        same_day = [event for event in public if event["day"] == day]
        same_title = [event for event in same_day if title_key(event["title"]) == key]
        exact = [event for event in same_title if place and normalized(event.get("place") or "") == place]
        if not day:
            result = ("hold", "날짜 미해석")
        elif date.fromisoformat(day) < today:
            result = ("skip", "지난 일정")
        elif any(word in reasons for word in ("취소", "변경", "연기", "실제 출연일", "여러 개")):
            result = ("hold", "변경 또는 실제 출연일 확인")
        elif keys[day, key] > 1 or len(exact) > 1:
            result = ("hold", "같은 날 여러 회차 또는 중복 후보")
        elif len(exact) == 1:
            result = (("hold", "공개 일정과 시작 시각이 다르거나 확인되지 않음")
                      if row.get("startKst") and row["startKst"] != exact[0].get("startKst")
                      else ("skip", "공개 일정과 같은 날짜·제목·장소"))
        elif venues[day, place] > 1:
            result = ("hold", "같은 날짜와 장소에 여러 수집 일정")
        elif not place or same_title or any(normalized(event.get("place") or "") == place for event in same_day):
            result = ("hold", "장소 미정 또는 기존 일정과 충돌")
        elif any(title_key(event["title"]) == key and not corroborated_tour_date(event, row, keys, key, place)
                 for event in public):
            result = ("hold", "기존 일정과 날짜 변경 또는 추가 회차 확인")
        elif row.get("timeStatus") == "timed":
            result = ("add", "명확한 신규 공연, 시작 시각 KST 명시")
        elif row.get("timeStatus") != "unspecified":
            result = ("hold", "시작 시각이 미정인지, 수집에서 빠졌는지 확인")
        else:
            result = ("add", "명확한 신규 일정, 시작 시각 명시적 미정")
        results.append({"day": day, "title": title, "decision": result[0], "reason": result[1]})
    return results


def public_events(payload):
    if payload.get("nextPageToken") or not isinstance(payload.get("documents"), list):
        raise ValueError("공개 일정 전체를 조회하지 못했습니다.")
    events = []
    for doc in payload["documents"]:
        fields = doc["fields"]
        timestamp = datetime.fromisoformat(fields["date"]["timestampValue"].replace("Z", "+00:00"))
        start = fields.get("startTime", {}).get("timestampValue")
        status = fields.get("timeStatus", {}).get("stringValue", "")
        start_kst = ""
        if status not in {"unspecified", "allDay"} and not fields.get("isAllDay", {}).get("booleanValue", False):
            start_kst = (datetime.fromisoformat(start.replace("Z", "+00:00")).astimezone(KST).strftime("%H:%M")
                         if start else fields.get("time", {}).get("stringValue", ""))
        events.append({
            "day": timestamp.astimezone(KST).date().isoformat(),
            "title": fields["title"]["stringValue"],
            "place": fields.get("place", {}).get("stringValue", ""),
            "startKst": start_kst,
        })
    return events


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("candidates", type=Path)
    parser.add_argument("public", type=Path)
    parser.add_argument("--today", type=date.fromisoformat, default=datetime.now(KST).date())
    parser.add_argument("--review-output", type=Path, help="Write only non-duplicate candidates for manual review")
    parser.add_argument("--notification-output", type=Path, help="Write only hashed review identifiers and reasons")
    parser.add_argument("--publish-output", type=Path, help="Separate eligible tours from items for manual review")
    args = parser.parse_args()
    candidates = json.loads(args.candidates.read_text(encoding="utf-8"))
    published = json.loads(args.public.read_text(encoding="utf-8"))
    if candidates.get("schemaVersion") != 1:
        raise ValueError("지원하지 않는 후보 형식입니다.")
    if args.notification_output and not args.review_output:
        parser.error("--notification-output requires --review-output")
    if args.publish_output and not args.review_output:
        parser.error("--publish-output requires --review-output")
    rows = candidates["candidates"]
    results = preview(rows, public_events(published), args.today)
    if args.review_output:
        kept = []
        eligible = []
        for row, result in zip(rows, results, strict=True):
            if (args.publish_output and len(eligible) < 5 and result["decision"] == "add"
                    and date.fromisoformat(row["localDate"]) > args.today
                    and (row.get("timeStatus") == "timed" or TOUR_TITLE.match(row["title"]))):
                eligible.append(row)
            elif result["decision"] != "skip":
                kept.append({**row, "reviewReasons": [result["reason"], *row.get("reviewReasons", [])]})
        if args.publish_output:
            args.publish_output.write_text(json.dumps({**candidates, "candidates": eligible}, ensure_ascii=False), encoding="utf-8")
        result = {**candidates, "candidates": kept}
        args.review_output.write_text(json.dumps(result, ensure_ascii=False), encoding="utf-8")
        if args.notification_output:
            args.notification_output.write_text(json.dumps(notification_status(result)), encoding="utf-8")
        counts = Counter(result["decision"] for result in results)
        print(f"공개 일정 대조: 중복·지난 일정 제외 {counts['skip']}건, 수동 검토 {len(kept)}건.")
    else:
        print(json.dumps(results, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
