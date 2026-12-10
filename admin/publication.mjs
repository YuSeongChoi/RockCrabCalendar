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
