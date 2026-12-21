import unittest
from datetime import date, datetime

from qwer_schedule_review import BASELINE, KST, Event, build_candidates, classify, load_baseline, parse_events


class FoldedSetlistTests(unittest.TestCase):
    def test_outer_events_resume_after_each_nested_setlist(self):
        page = """### 2026년
| 날짜 | 행사명 | 장소 | 셋리스트 | 비고 |
| 12월 20일 | First | Venue | 펼치기 · 접기

|   |   |
| --- | --- |
| Song | Video |
| Song | | |
| 12월 22일 | Second | Venue | 펼치기 · 접기

| Song | Video |
| 12월 27일 | Third | Taipei | |

Unrelated content.
| 12월 28일 | Not an event | Venue |
"""
        events, skipped = parse_events(page)
        self.assertEqual({event.title for event in events}, {"First", "Second", "Third"})
        self.assertEqual(skipped, 0)
from store_qwer_candidates import candidate_writes


class ScheduleReviewTests(unittest.TestCase):
    def test_tour_year_and_date_range_match_existing_schedules(self):
        page = r"""
## 월드 투어
| **QWER 2nd TOUR <[ROCKATION : ROCKET LAUNCH!!](https://namu.wiki/w/ROCKATION)>** |
| **날짜** | **국가 및 도시** | **장소** [\[22\]](https://namu.wiki/w/QWER#fn-22) | **비고** |
| **2027년** |
| 1월 2일 | [![](<Base64-Image-Removed>)![홍콩 국기](https://i.namu.wiki/example.svg)](https://namu.wiki/w/HongKong "홍콩") 홍콩 | ASIAWORLD-EXPO HALL 10 | |
| 1월 8일<br>~ 9일 | 싱가포르 | THE THEATRE AT MEDIACORP | |
"""
        events, skipped = parse_events(page)
        baseline = load_baseline(BASELINE.read_text(encoding="utf-8"))
        self.assertEqual(skipped, 0)
        self.assertEqual(sorted(item.day.isoformat() for item in events), [
            "2027-01-02", "2027-01-08", "2027-01-09",
        ])
        self.assertEqual({classify(item, baseline) for item in events}, {"기존 일정과 일치"})

    def test_event_table_uses_section_year_and_keeps_cancellation_for_review(self):
        page = r"""
### 2027년
| 날짜 | 행사명 | 장소 | 비고 |
| **01\. 08.** | 새 행사 | 공연장 | |
| ~~01. 09.~~ | 취소 행사 | 공연장 | 취소 |
| 1월 10일 ~ 11일 | 여러 날 행사 | 공연장 | |
| 02. 31. | 잘못된 날짜 | 공연장 | |
"""
        events, skipped = parse_events(page)
        self.assertEqual(skipped, 1)
        self.assertEqual({item.title: classify(item, []) for item in events}, {
            "새 행사": "신규 후보", "취소 행사": "확인 필요", "여러 날 행사": "확인 필요",
        })

    def test_block_page_is_a_collection_failure(self):
        with self.assertRaises(ValueError):
            parse_events("# Access denied")

    def test_world_tour_and_fan_concert_use_their_own_columns(self):
        page = """
## 팬 콘서트
| **The 1st Fan Concert < QWER >** |
| 날짜 | 장소 | 도시명 |
| 2027년 |
| 2월 6일(토) | 대한민국 국기<br>공연장 A | 서울 |

## 월드 투어
| **QWER 1ST WORLD TOUR < ROCKATION >** |
| 날짜 | 국가 및 도시 | 장소 | 비고 |
| **2027년** |
| 3월 20일<br>~ 21일 | 일본 국기 도쿄 | 공연장 B | |
"""
        events, skipped = parse_events(page)
        self.assertEqual(skipped, 0)
        self.assertEqual({(event.title.split()[-1], event.place, event.day.day) for event in events}, {
            ("서울", "공연장 A", 6), ("도쿄", "공연장 B", 20), ("도쿄", "공연장 B", 21),
        })

    def test_explicit_year_and_short_rollover_do_not_guess_missing_dates(self):
        page = """
| 날짜 | 행사명 | 장소 |
| 2027-01-02 | 연도 명시 | 공연장 |
| 1월 3일 | 연도 없음 | 공연장 |
| 2026년 12월 31일 ~ 1월 2일 | 연말 행사 | 공연장 |
| 2027년 1월 1일 ~ 1월 25일 | 긴 기간 | 공연장 |
"""
        events, skipped = parse_events(page)
        self.assertEqual(skipped, 2)
        self.assertEqual({item.title for item in events}, {"연도 명시", "연말 행사"})
        self.assertEqual(sorted(item.day.isoformat() for item in events if item.title == "연말 행사"), [
            "2026-12-31", "2027-01-01", "2027-01-02",
        ])

    def test_repeated_rows_and_venue_changes_keep_one_candidate_id(self):
        collected = datetime(2026, 12, 9, 9, 17, tzinfo=KST)
        first = Event("QWER 공연", date(2027, 1, 2), "장소 1", "")
        changed = Event("QWER 공연", first.day, "장소 2", "")
        original, = build_candidates([first, first], [], collected)
        updated, = build_candidates([changed], [], collected)
        conflict, = build_candidates([first, changed, first], [], collected)
        self.assertEqual(original["id"], updated["id"])
        self.assertEqual(original["id"], conflict["id"])
        self.assertEqual(conflict["classification"], "확인 필요")
        self.assertIsNone(conflict["place"])
        self.assertEqual([row["place"] for row in conflict["observations"]], ["장소 1", "장소 2"])
        self.assertEqual(build_candidates([changed, first], [], collected), [conflict])
        self.assertEqual(build_candidates([first], [], collected.replace(year=2028)), [])

    def test_unresolved_current_rows_keep_raw_date_without_fabricating_a_day(self):
        page = """
### 2025년
| 날짜 | 행사명 | 장소 |
| 2월 31일 | 지난 행 | 공연장 |

### 2026년
| 날짜 | 행사명 | 장소 |
| 12월 20일 | 확정 행 | 공연장 |
| 추후 공지 | 미정 행사 | 공연장 |
"""
        unresolved = []
        events, skipped = parse_events(page, unresolved, current_year=2026)
        self.assertEqual(skipped, 2)
        rows = build_candidates(events, [], datetime(2026, 12, 10, tzinfo=KST), unresolved)
        unknown = next(row for row in rows if row["classification"] == "미해석")
        self.assertIsNone(unknown["localDate"])
        self.assertEqual(unknown["sourceDateText"], "추후 공지")
        writes = candidate_writes({"schemaVersion": 1, "candidates": rows}, "fixture")
        self.assertEqual(writes[1]["update"]["fields"]["localDate"], {"nullValue": None})
