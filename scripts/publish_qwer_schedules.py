"""Create eligible public QWER schedules using the restricted collector account."""

import argparse
import json
import os
import sys
from pathlib import Path
from urllib.parse import urlencode

from store_qwer_candidates import candidate_writes, post


def publication_writes(payload, root):
    candidates = candidate_writes(payload, root, mark_publishable=True)
    if len(candidates) > 5:
        raise ValueError("한 번에 최대 5건만 자동 발행할 수 있습니다.")
    writes = []
    for candidate in candidates:
        document = candidate["update"]
        fields = document["fields"]
        timed = "explicitTimedDate" in fields
        if not timed and "explicitTbdDate" not in fields:
            raise ValueError("시작 시각이 명시된 공연 또는 시각 미정이 명시된 투어만 자동 발행할 수 있습니다.")
        writes.append({
            "update": {
                "name": f"{root}/schedules/{document['name'].rsplit('/', 1)[-1]}",
                "fields": {
                    "title": fields["title"], "place": fields["place"],
                    "date": fields["explicitTimedDate" if timed else "explicitTbdDate"],
                    "time": fields["explicitStartKst"] if timed else {"stringValue": ""},
                    "timeStatus": {"stringValue": "timed" if timed else "unspecified"},
                    **({"startTime": fields["explicitStartAt"]} if timed else {}),
                    "category": {"stringValue": "공연"}, "members": {"arrayValue": {}},
                    "shouldNotify": {"booleanValue": False}, "isAllDay": {"booleanValue": False},
                },
            },
            "currentDocument": {"exists": False},
        })
    return writes


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path)
    parser.add_argument("--emulator", action="store_true")
    args = parser.parse_args()
    try:
        project = os.environ["FIREBASE_PROJECT_ID"]
        if project != ("demo-rockcrab" if args.emulator else "rockcrabcalendar-9e261"):
            raise ValueError("발행 대상 프로젝트가 올바르지 않습니다.")
        root = f"projects/{project}/databases/(default)/documents"
        writes = publication_writes(json.loads(args.input.read_text(encoding="utf-8")), root)
        if writes:
            auth_host = ("http://127.0.0.1:9099/identitytoolkit.googleapis.com" if args.emulator
                         else "https://identitytoolkit.googleapis.com")
            db_host = "http://127.0.0.1:8080" if args.emulator else "https://firestore.googleapis.com"
            query = urlencode({"key": os.environ["FIREBASE_WEB_API_KEY"]})
            auth = post(f"{auth_host}/v1/accounts:signInWithPassword?{query}", {
                "email": os.environ["QWER_COLLECTOR_EMAIL"],
                "password": os.environ["QWER_COLLECTOR_PASSWORD"], "returnSecureToken": True,
            }, "수집 계정 인증")
            post(f"{db_host}/v1/{root}:commit", {"writes": writes}, "신규 공개 일정 발행", auth["idToken"])
    except (KeyError, ValueError, TypeError, OSError) as error:
        print(f"자동 발행 실패: {str(error) if type(error) is ValueError else type(error).__name__}", file=sys.stderr)
        return 1
    print(f"자동 공개 발행: {len(writes)}건")
    return 0


if __name__ == "__main__":
    sys.exit(main())
