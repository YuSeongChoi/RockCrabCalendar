import assert from 'node:assert/strict';
import test from 'node:test';
import { isExistingCandidate, legacyDocumentId, previewPublication, publicationFields } from './publication.mjs';

const record = {
  id: 'sample', original: { localDate: null },
  review: { state: 'pending', officialVerified: true, localDate: '2027-01-02', time: '19:30',
    timeZone: 'Asia/Seoul', title: 'QWER Live', place: 'Venue', category: '공연', members: ['Q'],
    sourceUrl: 'https://weverse.io/qwer/notice/1' },
};

test('Singapore rounds are hidden only for the exact published date without a saved review', () => {
  const place = 'THE THEATRE AT MEDIACORP';
  const candidate = { original: { title: 'QWER 2nd TOUR <ROCKATION : ROCKET LAUNCH!!> SINGAPORE',
    localDate: '2027-01-09', place }};
  const first = { title: 'QWER 2nd TOUR ROCKATION SINGAPORE', date: new Date('2027-01-07T15:00:00Z'), place };
  const second = { ...first, date: new Date('2027-01-08T15:00:00Z') };
  assert.equal(isExistingCandidate(candidate, [first]), false);
  assert.equal(isExistingCandidate(candidate, [first, second]), true);
  assert.equal(isExistingCandidate({ ...candidate, review: { state: 'held' } }, [first, second]), false);
});

test('preview requires official verification and a successful duplicate check', () => {
  assert.equal(previewPublication(record, []), '');
  assert.match(previewPublication(record, null), /대조/);
  assert.match(previewPublication({ ...record, review: null }, []), /미해석/);
  assert.match(previewPublication({ ...record, review: { ...record.review, officialVerified: false } }, []), /공식/);
  assert.match(previewPublication({ ...record, review: { ...record.review, sourceUrl: 'https://weverse.io.example/notice/1' } }, []), /링크/);
});

test('possible duplicates, held and published entries stay out of preview', () => {
  assert.match(previewPublication(record, [{ title: 'QWER LIVE!', date: new Date('2027-01-03T10:00:00Z') }]), /중복/);
  assert.match(previewPublication(record, [{ title: 'Different', place: 'Venue', date: new Date('2027-01-02T10:00:00Z') }]), /중복/);
  for (const state of ['held', 'published']) {
    assert.notEqual(previewPublication({ ...record, review: { ...record.review, state } }, []), '');
  }
});

test('Singapore late-night rounds retain separate legacy keys after crossing midnight in KST', async () => {
  const singapore = { ...record.review, time: '23:30', timeZone: 'Asia/Singapore',
    title: 'QWER Singapore', place: 'Singapore' };
  const first = publicationFields({ ...singapore, localDate: '2027-01-08' });
  const second = publicationFields({ ...singapore, localDate: '2027-01-09' });

  assert.equal(first.startTime.toISOString(), '2027-01-08T15:30:00.000Z');
  assert.equal(second.startTime.toISOString(), '2027-01-09T15:30:00.000Z');
  assert.equal(first.date.toISOString(), '2027-01-08T15:00:00.000Z');
  assert.equal(second.date.toISOString(), '2027-01-09T15:00:00.000Z');
  assert.equal(first.time, '00:30');
  assert.notEqual(await legacyDocumentId(first), await legacyDocumentId(second));
});

test('publication rejects both skipped and repeated local times at DST transitions', () => {
  const eastern = { ...record.review, timeZone: 'America/New_York' };
  for (const [localDate, time] of [['2027-03-14', '02:30'], ['2027-11-07', '01:30']]) {
    assert.throws(() => publicationFields({ ...eastern, localDate, time }), /시간대 전환/);
  }
});

test('publication without a time preserves the calendar day and does not invent a start instant', () => {
  const fields = publicationFields({ ...record.review, localDate: '2027-01-08',
    time: '', timeZone: 'Asia/Singapore' });

  assert.equal(fields.date.toISOString(), '2027-01-07T15:00:00.000Z');
  assert.equal(fields.timeStatus, 'unspecified');
  assert.equal(fields.isAllDay, false);
  assert.equal(fields.time, '');
  assert.equal(Object.hasOwn(fields, 'startTime'), false);
});
