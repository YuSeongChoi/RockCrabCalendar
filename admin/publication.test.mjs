import assert from 'node:assert/strict';
import test from 'node:test';
import { previewPublication } from './publication.mjs';

const record = {
  id: 'sample', original: { localDate: null },
  review: { state: 'pending', officialVerified: true, localDate: '2027-01-02', time: '19:30',
    timeZone: 'Asia/Seoul', title: 'QWER Live', place: 'Venue', category: '공연', members: ['Q'],
    sourceUrl: 'https://weverse.io/qwer/notice/1' },
};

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
