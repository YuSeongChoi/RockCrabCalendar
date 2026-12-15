"""Store collected candidates using a Firebase Auth collector account."""

import argparse
import json
import os
import re
import sys
from datetime import date, datetime, time, timezone
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode
from urllib.request import HTTPRedirectHandler, Request, build_opener

from qwer_schedule_review import KST, SOURCE, TOUR_TITLE


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def utc_timestamp(instant):
    return {"timestampValue": instant.astimezone(timezone.utc).isoformat().replace("+00:00", "Z")}


def post(url, payload, operation, token=None):
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = "Bearer " + token
    request = Request(url, json.dumps(payload).encode(), headers)
    try:
        with build_opener(NoRedirect()).open(request, timeout=25) as response:
            return json.load(response)
    except HTTPError as error:
        raise ValueError(f"{operation}: HTTP {error.code}") from None
    except (URLError, TimeoutError, ValueError):
        raise ValueError(f"{operation}: 응답을 확인할 수 없습니다.") from None


def candidate_writes(payload, root, *, mark_publishable=False):
    if payload.get("schemaVersion") != 1 or not isinstance(payload.get("candidates"), list):
        raise ValueError("지원하지 않는 후보 JSON 형식입니다.")
    writes = {}
    for candidate in payload["candidates"]:
        key = candidate["id"]
        day = candidate["localDate"]
        title = candidate["title"]
        place = candidate["place"]
        raw_date = candidate.get("sourceDateText")
        if (
            not re.fullmatch(r"[a-f0-9]{64}", key) or key in writes
            or candidate["sourceUrl"] != SOURCE
            or (day is not None and (date.fromisoformat(day).isoformat() != day or raw_date is not None))
            or (day is None and (not isinstance(raw_date, str) or not 0 < len(raw_date) <= 200))
            or not isinstance(title, str) or not 0 < len(title) <= 300
            or (place is not None and (not isinstance(place, str) or len(place) > 300))
        ):
            raise ValueError("후보 ID 또는 필수 필드가 올바르지 않습니다.")
        reasons = " / ".join(candidate["reviewReasons"])
        if place is None:
            places = sorted({row["place"] for row in candidate["observations"] if row["place"]})
            if places:
                reasons += " / 수집된 장소: " + ", ".join(places)
        fields = {
            "sourceUrl": {"stringValue": SOURCE},
            "localDate": {"nullValue": None} if day is None else {"stringValue": day},
            "title": {"stringValue": title},
            "place": {"nullValue": None} if place is None else {"stringValue": place},
            "reviewNote": {"stringValue": reasons[:1000]},
        }
        if raw_date is not None:
            fields["sourceDateText"] = {"stringValue": raw_date}
        if mark_publishable and day and place and not reasons:
            midnight = datetime.combine(date.fromisoformat(day), time(), KST)
            if candidate.get("timeStatus") == "unspecified" and TOUR_TITLE.match(title):
                fields["explicitTbdDate"] = utc_timestamp(midnight)
            if candidate.get("timeStatus") == "timed":
                start = candidate.get("startKst", "")
                if not re.fullmatch(r"(?:[01][0-9]|2[0-3]):[0-5][0-9]", start):
                    raise ValueError("자동 발행 시작 시각은 HH:mm 형식이어야 합니다.")
                fields["explicitTimedDate"] = utc_timestamp(midnight)
                fields["explicitStartAt"] = utc_timestamp(datetime.combine(midnight.date(), time.fromisoformat(start), KST))
                fields["explicitStartKst"] = {"stringValue": start}
        writes[key] = {
            "update": {"name": f"{root}/scheduleCandidates/{key}", "fields": fields},
            "updateTransforms": [{"fieldPath": "collectedAt", "setToServerValue": "REQUEST_TIME"}],
        }
    return list(writes.values())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path)
    parser.add_argument("--emulator", action="store_true")
    parser.add_argument("--mark-publishable", action="store_true")
    args = parser.parse_args()
    stored = 0
    try:
        settings = {key: os.environ.get(key) for key in (
            "FIREBASE_PROJECT_ID", "FIREBASE_WEB_API_KEY",
            "QWER_COLLECTOR_EMAIL", "QWER_COLLECTOR_PASSWORD",
        )}
        project = settings["FIREBASE_PROJECT_ID"] or ""
        if not re.fullmatch(r"[a-z][a-z0-9-]{4,28}[a-z0-9]", project):
            raise ValueError("FIREBASE_PROJECT_ID를 확인하세요.")
        if args.emulator != project.startswith("demo-"):
            raise ValueError("데모 프로젝트와 에뮬레이터 옵션은 함께 사용해야 합니다.")
        root = f"projects/{project}/databases/(default)/documents"
        writes = candidate_writes(json.loads(args.input.read_text(encoding="utf-8")), root,
                                  mark_publishable=args.mark_publishable)
        if not writes:
            print("비공개 후보 저장: 0건")
            return 0
        if not all(settings.values()):
            raise ValueError("Firebase 수집 계정 설정이 필요합니다.")
        auth_host = "http://127.0.0.1:9099/identitytoolkit.googleapis.com" if args.emulator else "https://identitytoolkit.googleapis.com"
        db_host = "http://127.0.0.1:8080" if args.emulator else "https://firestore.googleapis.com"
        query = urlencode({"key": settings["FIREBASE_WEB_API_KEY"]})
        auth = post(f"{auth_host}/v1/accounts:signInWithPassword?{query}", {
            "email": settings["QWER_COLLECTOR_EMAIL"],
            "password": settings["QWER_COLLECTOR_PASSWORD"], "returnSecureToken": True,
        }, "수집 계정 인증")
        for offset in range(0, len(writes), 10):
            batch = writes[offset:offset + 10]
            post(f"{db_host}/v1/{root}:commit", {"writes": batch}, "후보 저장", auth["idToken"])
            stored += len(batch)
    except (TypeError, KeyError, AttributeError, OSError, ValueError) as error:
        detail = str(error) if type(error) is ValueError else type(error).__name__
        print(f"비공개 후보 저장 실패: {detail} (확인된 저장 {stored}건)", file=sys.stderr)
        return 1
    print(f"비공개 후보 저장: {stored}건")
    return 0


if __name__ == "__main__":
    sys.exit(main())
