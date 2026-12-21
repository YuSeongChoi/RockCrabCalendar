"""Collect QWER concert candidates from Namu Wiki for a read-only review."""

from __future__ import annotations

import argparse
import html
import json
import os
import re
import sys
import unicodedata
from dataclasses import dataclass
from datetime import date, datetime, timedelta
from hashlib import sha256
from pathlib import Path
from urllib.parse import quote
from urllib.request import Request, urlopen
from zoneinfo import ZoneInfo

ROOT = Path(__file__).resolve().parents[1]
BASELINE = ROOT / "RockCrabCalendar/Modules/RockCrabDomain/Sources/RockCrabDomain/Resources/qwer-schedules.json"
SOURCE = "https://namu.wiki/w/" + quote("QWER/공연 및 행사")
KST = ZoneInfo("Asia/Seoul")
TOUR_CITIES = {"홍콩": "HONG KONG", "싱가포르": "SINGAPORE"}
TOUR_TITLE = re.compile(r"QWER \d+(?:st|nd|rd|th) (?:WORLD )?TOUR\b", re.I)
FAN_CONCERT_TITLE = re.compile(r"(?:The |QWER )?\d+(?:st|nd|rd|th) Fan Concert\b", re.I)
TABLE_HEADERS = {
    ("행사명", "장소"): "event",
    ("공연명", "장소"): "event",
    ("국가 및 도시", "장소"): "tour",
    ("장소", "도시명"): "fan_concert",
}
FLAG_PREFIX = re.compile(r"^\[?[^\[\]]+? 국기\]?\s+")
START_HEADERS = {"시작 시간", "시작 시각", "공연 시작 시간", "공연 시작 시각"}
KST_START = re.compile(r"([01][0-9]|2[0-3]):([0-5][0-9])\s*(?:KST|\(KST\)|\(한국 시간\))", re.I)


@dataclass(frozen=True)
class Event:
    title: str
    day: date
    place: str
    note: str
    explicit_tbd_tour: bool = False
    start_kst: str = ""


def fetch_markdown():
    token = os.environ.get("FIRECRAWL_API_KEY", "").strip()
    if not token:
        raise ValueError("FIRECRAWL_API_KEY 설정이 필요합니다.")
    request = Request(
        "https://api.firecrawl.dev/v2/scrape",
        data=json.dumps({"url": SOURCE, "formats": ["markdown"], "maxAge": 0}).encode(),
        headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"},
    )
    with urlopen(request, timeout=65) as response:
        payload = json.loads(response.read(4_000_001))
    data = payload.get("data") or {}
    markdown = data.get("markdown")
    if not payload.get("success") or data.get("metadata", {}).get("statusCode") != 200 or not markdown:
        raise ValueError("Firecrawl에서 정상 문서를 읽지 못했습니다.")
    return markdown


def cell_text(value):
    value = re.sub(r"!\[[^\]]*\]\([^)]*\)", "", value)
    value = re.sub(r"\[\\\[\d+\\\]\]\([^)]*\)", "", value)
    value = re.sub(r"\[([^\[\]]*)\]\([^)]*\)", r"\1", value)
    value = re.sub(r"<br\s*/?>", " ", value, flags=re.I)
    value = re.sub(r"\\([.*~])", r"\1", value)
    return " ".join(html.unescape(value).replace("**", "").strip().split())


def event_days(value, year):
    value = unicodedata.normalize("NFKC", value).replace("〜", "~")
    value = re.sub(r"(?<=\d|일)\s*\([월화수목금토일](?:요일)?\)", "", value)
    if re.fullmatch(r"20\d{2}-\d{2}-\d{2}", value):
        return [date.fromisoformat(value)]
    match = re.fullmatch(
        r"(?:(20\d{2})\s*(?:년|\.)\s*)?(\d{1,2})\s*(?:월|\.)\s*(\d{1,2})\s*일?\.?"
        r"(?:\s*[~–—-]\s*(?:(20\d{2})\s*(?:년|\.)\s*)?"
        r"(?:(\d{1,2})\s*(?:월|\.)\s*)?(\d{1,2})\s*일?\.?)?",
        value,
    )
    if not match:
        return []
    first_year, month, day, end_year, end_month, end_day = (
        int(part) if part else None for part in match.groups()
    )
    year = first_year or year
    if year is None:
        return []
    start = date(year, month, day)
    finish = date(end_year or year + (month == 12 and end_month == 1), end_month or month, end_day or day)
    span = (finish - start).days
    if not 0 <= span <= 7:
        return []
    return [start + timedelta(days=offset) for offset in range(span + 1)]


def parse_events(markdown, unresolved=None, *, current_year=None):
    year = None
    section_year = None
    table = None
    series = ""
    folded_setlist = False
    event_columns = 0
    recognized_tables = 0
    events = set()
    skipped = 0
    for raw in markdown.splitlines():
        if raw.startswith("#"):
            table = None
            folded_setlist = False
            series = ""
            year_match = re.search(r"\b(20\d{2})년", raw)
            section_year = int(year_match[1]) if year_match else None
            year = section_year
            continue
        if not raw.startswith("|"):
            if folded_setlist and not raw.strip():
                continue
            table = None
            folded_setlist = False
            series = ""
            year = section_year
            continue
        parts = re.split(r"(?<!\\)\|", raw.strip())[1:]
        if parts and not parts[-1]:
            parts.pop()
        cells = [cell_text(cell) for cell in parts]
        if not cells:
            continue
        if len(cells) == 1:
            year_match = re.fullmatch(r"(20\d{2})년", cells[0])
            if year_match:
                year = int(year_match[1])
            elif TOUR_TITLE.match(cells[0]) or FAN_CONCERT_TITLE.match(cells[0]):
                series = cells[0]
                year = section_year
                table = None
            continue
        if cells[0] == "날짜" and len(cells) >= 3:
            table = TABLE_HEADERS.get(tuple(cells[1:3]))
            folded_setlist = False
            event_columns = len(cells) if table == "event" and "셋리스트" in cells[3:] else 0
            time_columns = [i for i, label in enumerate(cells[3:], 3) if label in START_HEADERS]
            start_column = time_columns[0] if len(time_columns) == 1 and (
                table in {"tour", "fan_concert"} or tuple(cells[1:3]) == ("공연명", "장소")
            ) else None
            recognized_tables += table is not None
            continue
        if not table or len(cells) < 3 or not cells[1]:
            continue
        if folded_setlist and not re.match(r"^(?:~~)?(?:\d|미정|추후)", cells[0]):
            continue
        title, place = cells[1:3]
        if table in {"tour", "fan_concert"}:
            if not series:
                skipped += 1
                continue
            if table == "fan_concert":
                title, place = place, title
                place = FLAG_PREFIX.sub("", place)
            city = FLAG_PREFIX.sub("", title)
            if not city:
                skipped += 1
                continue
            title = f"{series} {TOUR_CITIES.get(city, city)}"
        if normalized(place) in {"미정", "장소미정", "추후공지", "tbd", "tba"} or not normalized(place):
            place = ""
        try:
            days = event_days(cells[0].strip("~") if cells[0].startswith("~~") else cells[0], year)
        except ValueError:
            days = []
        if not days:
            date_text = cells[0]
            if re.match(r"^(?:~~)?(?:\d|미정|추후)", date_text):
                skipped += 1
                if unresolved is not None and (year is None or current_year is None or year >= current_year
                        or any(int(value) >= current_year for value in re.findall(r"\b20\d{2}\b", date_text))):
                    unresolved.append((title, place, date_text))
            continue
        # Firecrawl interrupts the outer row at the fold and emits a nested table.
        folded_setlist = bool(table == "event" and event_columns and len(cells) <= event_columns
                              and any("펼치기 · 접기" in cell for cell in cells[3:]))
        # Retain a reason for review without reproducing the wiki's notes.
        note = "취소·변경 표기 확인" if cells[0].startswith("~~") or any(
            re.search(r"취소|연기|변경", cell) for cell in cells[3:]
        ) else ""
        if len(days) > 1 and table == "event" and not note:
            note = "행사 기간 중 실제 출연일 확인"
        explicit_tbd = table == "tour" and not note and len(cells) == 4 and cells[3] in {
            "시간 미정", "시작 시간 미정", "시작 시각 미정", "공연 시간 미정",
        }
        start = (KST_START.fullmatch(cells[start_column]) if not note and len(days) == 1
                 and start_column is not None and start_column < len(cells) else None)
        start_kst = ":".join(start.groups()) if start else ""
        events.update(Event(title, day, place, note, explicit_tbd, start_kst) for day in days)
    if not recognized_tables or not events:
        raise ValueError("나무위키 공연 표 형식 또는 날짜를 확인하세요.")
    return events, skipped


def load_baseline(source):
    entries = json.loads(source)
    if not isinstance(entries, list) or not entries:
        raise ValueError("일정 기준 파일이 비어 있거나 목록이 아닙니다.")
    rows = []
    for item in entries:
        fields = ("day", "title", "place", "time")
        if not isinstance(item, dict) or not all(isinstance(item.get(key), str) for key in fields):
            raise ValueError("일정 기준 파일의 필드 형식이 올바르지 않습니다.")
        rows.append((date.fromisoformat(item["day"]), item["title"], item["place"], item["time"]))
    return rows


def normalized(value):
    return "".join(c for c in unicodedata.normalize("NFKC", value).casefold() if c.isalnum())


def title_key(title):
    key = normalized(title)
    return re.sub(r"rockation(?:rocketlaunch)?(?:in)?(?=hongkong$|singapore$)", "rockation", key)


def classify(event, baseline):
    matches = [row for row in baseline if title_key(row[1]) == title_key(event.title)]
    same_day = [row for row in matches if row[0] == event.day]
    if event.note or not event.place or len(same_day) > 1:
        return "확인 필요"
    if same_day:
        return "기존 일정과 일치" if normalized(same_day[0][2]) == normalized(event.place) else "변경 의심"
    if matches or any(
        row[0] == event.day and normalized(row[2]) == normalized(event.place) for row in baseline
    ):
        return "확인 필요"
    return "신규 후보"


def build_candidates(events, baseline, collected_at, unresolved=()):
    groups = {}
    for event in events:
        if event.day >= collected_at.astimezone(KST).date():
            key = (event.day.isoformat(), title_key(event.title) or event.title)
            groups.setdefault(key, set()).add(event)

    candidates = []
    for (day, title), rows in sorted(groups.items()):
        identifier = "\n".join((SOURCE, day, title))
        observations = sorted(rows, key=lambda row: (row.title, row.place, row.note, row.explicit_tbd_tour, row.start_kst))
        event = observations[0]
        places = {normalized(row.place) for row in observations if row.place}
        reasons = {row.note for row in observations if row.note}
        if len(places) > 1:
            reasons.add("같은 날짜와 제목에 장소가 여러 개입니다.")
        times = {row.start_kst for row in observations}
        if len(times) > 1:
            reasons.add("같은 회차의 시작 시각 표기가 여러 개입니다.")
        place = next((row.place for row in observations if row.place), "") if len(places) == 1 else ""
        timing = {}
        if place and not reasons and all(row.place for row in observations):
            if event.start_kst:
                timing = {"timeStatus": "timed", "startKst": event.start_kst}
            elif all(row.explicit_tbd_tour for row in observations):
                timing = {"timeStatus": "unspecified"}
        event = Event(event.title, event.day, place, event.note)
        candidates.append({
            "id": sha256(identifier.encode("utf-8")).hexdigest(),
            "sourceUrl": SOURCE,
            "localDate": day,
            "collectedAt": collected_at.isoformat(timespec="seconds"),
            "title": event.title,
            "place": place or None,
            "classification": "확인 필요" if reasons else classify(event, baseline),
            **timing,
            "reviewReasons": sorted(reasons or (set() if timing else {"시작 시각 확인"})),
            "observations": [
                {"title": row.title, "place": row.place or None, "reviewReason": row.note or None}
                for row in observations
            ],
        })
    unresolved_ids = set()
    for title, place, date_text in sorted(set(unresolved)):
        identifier = "\n".join((SOURCE, "unresolved", normalized(date_text), normalized(title), normalized(place)))
        key = sha256(identifier.encode("utf-8")).hexdigest()
        if key in unresolved_ids:
            continue
        unresolved_ids.add(key)
        candidates.append({
            "id": key,
            "sourceUrl": SOURCE, "localDate": None, "title": title, "place": place or None,
            "collectedAt": collected_at.isoformat(timespec="seconds"),
            "classification": "미해석", "sourceDateText": date_text[:200],
            "reviewReasons": ["원본 날짜에서 단일 공연일을 확정할 수 없습니다."], "observations": [],
        })
    return candidates


def safe(value):
    escaped = html.escape(value, quote=True)
    return re.sub(r"[^\w\s;& #.,:!()/-]", lambda match: f"&#{ord(match[0])};", escaped)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--markdown", type=Path, help="Read a local snapshot without calling Firecrawl")
    parser.add_argument("--json-output", type=Path, help="Write structured candidates to a local file")
    args = parser.parse_args()
    print("# QWER 공연 일정 검토")
    print(f"\n후보 출처: [나무위키 공연 및 행사]({SOURCE})")
    print("\n공식 확인: [Weverse 공지](https://weverse.io/qwer/notice) · [네이버 공식 카페 일정](https://cafe.naver.com/f-e/cafes/30157532/menus/130)")
    print("\n번들 일정과 날짜·제목·장소를 비교합니다. 시작 시각과 Firestore 등록 여부는 발행 전에 별도로 확인하세요.")

    try:
        baseline = load_baseline(BASELINE.read_text(encoding="utf-8"))
        markdown = args.markdown.read_text(encoding="utf-8") if args.markdown else fetch_markdown()
        collected_at = datetime.now(KST)
        unresolved = []
        events, skipped = parse_events(markdown, unresolved, current_year=collected_at.year)
        candidates = build_candidates(events, baseline, collected_at, unresolved)
        if args.json_output:
            payload = {"schemaVersion": 1, "skippedRows": skipped, "candidates": candidates}
            args.json_output.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    except (OSError, ValueError) as error:
        print(f"\n## 수집 실패\n\n{safe(str(error))}")
        return 1

    if candidates:
        print("\n| 상태 | 날짜(현지) | 공연 | 장소 | 확인 사항 |")
        print("| --- | --- | --- | --- | --- |")
        for candidate in candidates:
            reasons = safe(", ".join(candidate["reviewReasons"]))
            title = safe(candidate["title"])
            place = safe(candidate["place"] or "미정")
            day = safe(candidate["localDate"] or candidate.get("sourceDateText", "미정"))
            print(f"| {candidate['classification']} | {day} | {title} | {place} | {reasons} |")
    else:
        print("\n읽을 수 있는 표에서 예정 공연이 발견되지 않았습니다.")
    if skipped:
        print(f"\n해석하지 못한 날짜 또는 투어 행 {skipped}건이 있습니다. 원본 표를 확인하세요.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
