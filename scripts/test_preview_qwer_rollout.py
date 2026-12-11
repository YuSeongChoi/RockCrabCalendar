import unittest
from datetime import date

from preview_qwer_rollout import preview, public_events


class RolloutPreviewTests(unittest.TestCase):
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
