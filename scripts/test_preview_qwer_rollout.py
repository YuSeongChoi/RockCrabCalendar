import unittest
from datetime import date, datetime

from preview_qwer_rollout import preview, publication_plan, public_events
from qwer_schedule_review import KST, build_candidates, parse_events


class RolloutPreviewTests(unittest.TestCase):
    def test_crawl_to_public_payload_keeps_two_dates_and_skips_replay(self):
        markdown = """
| QWER 2nd TOUR <ROCKATION : ROCKET LAUNCH!!> |
| 날짜 | 국가 및 도시 | 장소 | 시작 시각 | 참여 멤버 |
| 2027년 |
| 1월 8일 ~ 9일 | 싱가포르 | THE THEATRE AT MEDIACORP | 미정 | 전원 |
| 1월 12일 | 방콕 | 기타 공연장 | | 전원 |
"""
        now = datetime(2026, 12, 11, tzinfo=KST)
        events, _ = parse_events(markdown)
        rows = build_candidates(events, [], now)
        results = publication_plan(rows, [], now.date(), {})
        self.assertEqual([row["decision"] for row in results], ["add", "add", "hold"])
        self.assertNotEqual(results[0]["id"], results[1]["id"])
        fields = results[0]["publicFields"]
        self.assertEqual(fields["date"], "2027-01-08T00:00:00+09:00")
        self.assertFalse(fields["shouldNotify"])
        self.assertNotIn("sourceUrl", fields)
        self.assertNotIn("startTime", fields)
        public = [{"day": result["day"], **result["publicFields"]} for result in results[:2]]
        self.assertEqual([row["decision"] for row in publication_plan(rows, public, now.date(), {})],
                         ["skip", "skip", "hold"])
        self.assertEqual(publication_plan(rows, [], now.date(), {rows[0]["id"]: {"state": "held"}})[0]["decision"], "hold")

    def test_confirmed_time_requires_zone_and_converts_to_korean_clock(self):
        markdown = """
| QWER 2nd TOUR <ROCKATION> |
| 날짜 | 국가 및 도시 | 장소 | 시작 시각 | 참여 멤버 |
| 2027년 |
| 1월 8일 | 싱가포르 | 공연장 A | 19:00 (Asia/Singapore) | 전원 |
| 1월 9일 | 홍콩 | 공연장 B | 19:00 | 전원 |
"""
        now = datetime(2026, 12, 11, tzinfo=KST)
        events, _ = parse_events(markdown)
        rows = build_candidates(events, [], now)
        timed, unknown = publication_plan(rows, [], now.date(), {})
        self.assertEqual(timed["decision"], "add")
        self.assertEqual(timed["publicFields"]["time"], "20:00")
        self.assertEqual(timed["publicFields"]["startTime"], "2027-01-08T11:00:00+00:00")
        self.assertEqual(unknown["decision"], "hold")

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
