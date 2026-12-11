"""Classify collected candidates without writing to Firestore."""

import argparse
import json
from collections import Counter
from datetime import date, datetime, time, timezone
from hashlib import sha256
from pathlib import Path
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

from qwer_schedule_review import KST, SOURCE, TOUR_TITLE, normalized, title_key


def corroborated_tour_date(event, row, keys, key, place):
    return (
        TOUR_TITLE.match(row["title"]) and event["day"]
        and abs((date.fromisoformat(event["day"]) - date.fromisoformat(row["localDate"])).days) == 1
        and normalized(event.get("place") or "") == place
        and keys[event["day"], key] == 1
    )


def preview(candidates, public, today):
    keys = Counter((row.get("localDate"), title_key(row["title"])) for row in candidates)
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
            result = ("skip", "공개 일정과 같은 날짜·제목·장소")
        elif not place or same_title or any(normalized(event.get("place") or "") == place for event in same_day):
            result = ("hold", "장소 미정 또는 기존 일정과 충돌")
        elif any(title_key(event["title"]) == key and not corroborated_tour_date(event, row, keys, key, place)
                 for event in public):
            result = ("hold", "기존 일정과 날짜 변경 또는 추가 회차 확인")
        elif row.get("timeStatus") not in {"unspecified", "timed"}:
            result = ("hold", "시작 시각이 미정인지, 수집에서 빠졌는지 확인")
        else:
            result = ("add", "명확한 신규 일정")
        results.append({"day": day, "title": title, "decision": result[0], "reason": result[1]})
    return results


def public_events(payload):
    if payload.get("nextPageToken") or not isinstance(payload.get("documents"), list):
        raise ValueError("공개 일정 전체를 조회하지 못했습니다.")
    events = []
    for doc in payload["documents"]:
        fields = doc["fields"]
        timestamp = datetime.fromisoformat(fields["date"]["timestampValue"].replace("Z", "+00:00"))
        events.append({
            "day": timestamp.astimezone(KST).date().isoformat(),
            "title": fields["title"]["stringValue"],
            "place": fields.get("place", {}).get("stringValue", ""),
        })
    return events


def publication_plan(candidates, public, today, reviews):
    """Build a dry-run plan. Never publish or provision credentials."""
    if not isinstance(reviews, dict):
        raise ValueError("검토 상태를 확인하지 못했습니다.")
    decisions = preview(candidates, public, today)
    results = []
    used = set()
    for row, decision in zip(candidates, decisions, strict=True):
        identifier = row["id"]
        prior = reviews.get(identifier, {}).get("state")
        if prior == "published":
            decision = {**decision, "decision": "skip", "reason": "이미 발행됨"}
        elif prior in {"held", "pending"}:
            decision = {**decision, "decision": "hold", "reason": "관리자 검토 기록 유지"}
        if decision["decision"] != "add":
            results.append({"id": identifier, **decision})
            continue

        members = row.get("members")
        key = "\n".join((SOURCE, row["localDate"], title_key(row["title"]) or row["title"]))
        expected_id = sha256(key.encode()).hexdigest()
        if row.get("sourceUrl") != SOURCE or identifier != expected_id:
            reason = "수집 출처 또는 후보 ID 확인"
        elif (not isinstance(members, list) or not members
              or any(member not in ("Q", "W", "E", "R") for member in members)
              or len(set(members)) != len(members)):
            reason = "참여 멤버 확인"
        elif row.get("namedTourStop") is not True or not TOUR_TITLE.match(row["title"]):
            reason = "실제 QWER 출연 회차 확인"
        elif row["localDate"] <= today.isoformat() or not 0 < len(row["title"]) <= 300 or len(row["place"]) > 300:
            reason = "행사 날짜 또는 입력 범위 확인"
        elif identifier in used:
            reason = "같은 후보 ID 중복"
        else:
            local = date.fromisoformat(row["localDate"])
            start = None
            if row["timeStatus"] == "timed":
                try:
                    wall = datetime.combine(local, time.fromisoformat(row["localTime"]))
                    zone = ZoneInfo(row["timeZone"])
                    instants = {wall.replace(tzinfo=zone, fold=fold).astimezone(timezone.utc) for fold in (0, 1)}
                    valid = [value for value in instants if value.astimezone(zone).replace(tzinfo=None) == wall]
                    if len(valid) != 1:
                        raise ValueError("ambiguous local time")
                    start, = valid
                except (ValueError, KeyError, ZoneInfoNotFoundError):
                    results.append({"id": identifier, **decision, "decision": "hold", "reason": "시작 시각 또는 시간대 확인"})
                    continue
            korean = start.astimezone(KST) if start else None
            used.add(identifier)
            instant = datetime.combine(korean.date() if korean else local, time.min, KST)
            if instant.date().isoformat() != row["localDate"]:
                duplicate_results = preview([{**row, "localDate": instant.date().isoformat()}], public, today)
                if duplicate_results[0]["decision"] != "add":
                    results.append({"id": identifier, **duplicate_results[0]})
                    continue
            results.append({"id": identifier, **decision, "publicFields": {
                "title": row["title"], "date": instant.isoformat(), "time": korean.strftime("%H:%M") if korean else "",
                "timeStatus": row["timeStatus"], "place": row["place"], "category": "공연",
                **({"startTime": start.isoformat()} if start else {}),
                "members": members, "isAllDay": False, "shouldNotify": False,
            }})
            continue
        results.append({"id": identifier, **decision, "decision": "hold", "reason": reason})
    return results


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("candidates", type=Path)
    parser.add_argument("public", type=Path)
    parser.add_argument("--today", type=date.fromisoformat, default=datetime.now(KST).date())
    parser.add_argument("--review-output", type=Path, help="Write only non-duplicate candidates for manual review")
    parser.add_argument("--publication-plan", action="store_true", help="Preview publication payloads; does not write")
    parser.add_argument("--reviews", type=Path, help="Local JSON mapping candidate IDs to saved review states")
    args = parser.parse_args()
    candidates = json.loads(args.candidates.read_text(encoding="utf-8"))
    published = json.loads(args.public.read_text(encoding="utf-8"))
    if candidates.get("schemaVersion") != 1:
        raise ValueError("지원하지 않는 후보 형식입니다.")
    rows = candidates["candidates"]
    if args.publication_plan:
        if args.review_output or not args.reviews:
            parser.error("--publication-plan requires --reviews and cannot use --review-output")
        reviews = json.loads(args.reviews.read_text(encoding="utf-8"))
        print(json.dumps(publication_plan(rows, public_events(published), args.today, reviews),
                         ensure_ascii=False, indent=2))
        return
    results = preview(rows, public_events(published), args.today)
    if args.review_output:
        kept = []
        for row, result in zip(rows, results, strict=True):
            if result["decision"] != "skip":
                kept.append({**row, "reviewReasons": [result["reason"], *row.get("reviewReasons", [])]})
        args.review_output.write_text(json.dumps({**candidates, "candidates": kept}, ensure_ascii=False), encoding="utf-8")
        counts = Counter(result["decision"] for result in results)
        print(f"공개 일정 대조: 중복·지난 일정 제외 {counts['skip']}건, 수동 검토 {len(kept)}건.")
    else:
        print(json.dumps(results, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
