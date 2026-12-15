import unittest
from datetime import date, datetime

from preview_qwer_rollout import notification_status, preview, public_events
from publish_qwer_schedules import publication_writes
from qwer_schedule_review import KST, build_candidates, parse_events


class RolloutPreviewTests(unittest.TestCase):
    def test_timed_concert_needs_unambiguous_date_place_and_kst(self):
        page = """
## 2027년
| 날짜 | 공연명 | 장소 | 시작 시각 |
| 1월 8일 | Confirmed | Theatre | 19:00 KST |
| 1월 9일 | Unclear | Theatre | 19:00 |
| 1월 10일 | Conflicting | Theatre | 19:00 KST |
| 1월 10일 | Conflicting | Theatre | 20:00 KST |
| 1월 11일 | No venue | 추후 공지 | 19:00 KST |
| 1월 12일~13일 | Multi-day | Theatre | 19:00 KST |
"""
        now = datetime(2026, 12, 15, tzinfo=KST)
        rows = build_candidates(parse_events(page)[0], [], now)
        self.assertEqual([r["decision"] for r in preview(rows, [], now.date())], ["add"] + ["hold"] * 5)
        writes = publication_writes({"schemaVersion": 1, "candidates": rows[:1]}, "root")
        fields = writes[0]["update"]["fields"]
        self.assertEqual(fields["time"], {"stringValue": "19:00"})
        self.assertEqual(fields["date"], {"timestampValue": "2027-01-07T15:00:00Z"})
        self.assertEqual(fields["startTime"], {"timestampValue": "2027-01-08T10:00:00Z"})
        public = public_events({"documents": [{"fields": fields}]})
        self.assertEqual(preview(rows[:1], public, now.date())[0]["decision"], "skip")
        self.assertEqual(preview(rows[:1], [{**public[0], "startKst": "20:00"}], now.date())[0]["decision"], "hold")
        with self.assertRaises(ValueError):
            publication_writes({"schemaVersion": 1, "candidates": [{**rows[0], "reviewReasons": ["changed"]}]}, "root")

    def test_only_explicit_time_unknown_tour_can_be_written(self):
        page = """
## 2027년
| QWER 2nd TOUR |
| 날짜 | 국가 및 도시 | 장소 | 비고 |
| 1월 8일 | 싱가포르 | Theatre | 시작 시각 미정 |
| 1월 9일 | 도쿄 | Venue | |
"""
        events, _ = parse_events(page)
        rows = build_candidates(events, [], datetime(2026, 12, 15, tzinfo=KST))
        self.assertEqual([r["decision"] for r in preview(rows, [], date(2026, 12, 15))], ["add", "hold"])
        writes = publication_writes({"schemaVersion": 1, "candidates": rows[:1]}, "root")
        self.assertEqual(writes[0]["currentDocument"], {"exists": False})
        self.assertEqual(writes[0]["update"]["fields"]["date"], {"timestampValue": "2027-01-07T15:00:00Z"})
        with self.assertRaises(ValueError):
            publication_writes({"schemaVersion": 1, "candidates": rows[1:]}, "root")

    def test_notification_fingerprints_hide_content_and_ignore_reason_order(self):
        key = "a" * 64
        rows = {"schemaVersion": 1, "candidates": [{"id": key, "title": "Private", "reviewReasons": ["A", "B"]}]}
        original = notification_status(rows)
        rows["candidates"][0]["reviewReasons"] = ["B", "A", "A"]
        self.assertEqual(notification_status(rows), original)
        rows["candidates"][0]["reviewReasons"] = ["C"]
        self.assertNotEqual(notification_status(rows), original)
        self.assertEqual(set(original), {"schemaVersion", "fingerprints"})

    def test_singapore_two_dates_are_distinct(self):
        published_title = "QWER 2nd TOUR ROCKATION SINGAPORE"
        title = "QWER 2nd TOUR <ROCKATION : ROCKET LAUNCH!!> SINGAPORE"
        place = "THE THEATRE AT MEDIACORP"
        days = ("2027-01-08", "2027-01-09")
        candidates = [{"title": title, "localDate": day, "place": place, "timeStatus": "unspecified"} for day in days]
        public = [{"title": published_title, "day": day, "place": place} for day in days]
        today = date(2026, 12, 11)
        self.assertEqual([row["decision"] for row in preview(candidates, public, today)], ["skip", "skip"])
        self.assertEqual([row["decision"] for row in preview(candidates, public[:1], today)], ["skip", "add"])
        self.assertEqual(preview(candidates[1:], public[:1], today)[0]["decision"], "hold")

    def test_missing_time_differs_from_explicitly_unspecified(self):
        row = {"title": "QWER LIVE", "localDate": "2027-01-02", "place": "Venue"}
        today = date(2026, 12, 11)
        self.assertEqual(preview([row], [], today)[0]["decision"], "hold")
        self.assertEqual(preview([{**row, "timeStatus": "unspecified"}], [], today)[0]["decision"], "add")
        self.assertEqual(preview([{**row, "localDate": None}], [], today)[0]["decision"], "hold")

    def test_partial_public_snapshot_is_rejected(self):
        with self.assertRaises(ValueError):
            public_events({"documents": [], "nextPageToken": "next"})
