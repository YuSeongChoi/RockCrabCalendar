const KST = 'Asia/Seoul';
const clock = zone => new Intl.DateTimeFormat('en-CA', {
  timeZone: zone, year: 'numeric', month: '2-digit', day: '2-digit',
  hour: '2-digit', minute: '2-digit', hourCycle: 'h23',
});
function wallTime(format, instant) {
  const parts = Object.fromEntries(format.formatToParts(instant).map(({ type, value }) => [type, value]));
  return `${parts.year}-${parts.month}-${parts.day}T${parts.hour}:${parts.minute}`;
}

export function publicationFields(review) {
  const day = new Date(`${review.localDate}T00:00:00Z`);
  if (!/^20\d{2}-\d{2}-\d{2}$/.test(review.localDate)
      || !Number.isFinite(+day) || day.toISOString().slice(0, 10) !== review.localDate) {
    throw new Error('올바른 행사 날짜를 입력해 주세요.');
  }
  if (!review.sourceUrl.startsWith('https://') || !review.members.length) {
    throw new Error('발행 전에 공식 출처와 참여 멤버를 확인해 주세요.');
  }
  let startTime;
  const korean = clock(KST);
  if (review.time) {
    const format = clock(review.timeZone);
    const target = `${review.localDate}T${review.time}`;
    const naive = Date.parse(target + 'Z');
    const offsets = new Set([-1, 0, 1].map(delta => {
      const sample = naive + delta * 86400000;
      return Date.parse(wallTime(format, sample) + 'Z') - sample;
    }));
    const matches = [...offsets].map(offset => naive - offset)
      .filter(instant => wallTime(format, instant) === target);
    if (matches.length !== 1) throw new Error('시간대 전환으로 시작 시각이 모호합니다.');
    startTime = new Date(matches[0]);
  }
  const [date, time] = startTime ? wallTime(korean, startTime).split('T') : [review.localDate, ''];
  return {
    title: review.title, date: new Date(date + 'T00:00:00+09:00'),
    time, isAllDay: false, timeStatus: startTime ? 'timed' : 'unspecified',
    ...(startTime ? { startTime } : {}),
    place: review.place, category: review.category, members: review.members,
    shouldNotify: false, sourceUrl: review.sourceUrl,
  };
}

export async function legacyDocumentId(fields) {
  const normalize = value => value.trim().replace(/\s+/g, ' ').toLowerCase();
  const [day] = wallTime(clock(KST), fields.date).split('T');
  const input = [day, ...[fields.title, fields.place, fields.category].map(normalize)].join('|');
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(input));
  return 'rc_' + [...new Uint8Array(digest).slice(0, 10)]
    .map(byte => byte.toString(16).padStart(2, '0')).join('');
}

const comparable = value => (value ?? '').normalize('NFKC').toLowerCase().replace(/[^\p{L}\p{N}]/gu, '');

export function previewPublication(record, existing) {
  const review = record.review;
  if (review?.state === 'published') return '발행 완료';
  if (review?.state === 'held') return '운영자 보류';
  if (/취소|변경|연기/.test(record.original.reviewNote ?? '')) return '취소·변경 확인 필요';
  if (!review && !record.original.localDate) return '원본 날짜 미해석';
  if (!review?.officialVerified) return '공식 공지 대조 필요';
  let source;
  try { source = new URL(review.sourceUrl); } catch { return '공식 공지 링크 확인 필요'; }
  if (source.protocol !== 'https:' || !['weverse.io', 'cafe.naver.com'].includes(source.hostname)) {
    return '공식 공지 링크 확인 필요';
  }
  if (!/^([01]\d|2[0-3]):[0-5]\d$/.test(review.time) || !review.timeZone || !review.place
      || !review.title || !review.members?.length) {
    return '행사 정보 확인 필요';
  }
  let fields;
  try { fields = publicationFields(review); } catch { return '행사 날짜·시간 확인 필요'; }
  if (existing === null) return '공개 일정과 대조 필요';
  const officeDay = instant => wallTime(clock(KST), instant).slice(0, 10);
  const day = officeDay(fields.date);
  if (existing.some(item => item.id === record.id || comparable(item.title) === comparable(fields.title)
    || (item.date && officeDay(item.date) === day && comparable(item.place) === comparable(fields.place)))) {
    return '중복·기존 일정 변경 확인 필요';
  }
  return '';
}
