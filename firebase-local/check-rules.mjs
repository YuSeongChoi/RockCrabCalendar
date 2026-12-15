import assert from 'node:assert/strict';
import { Buffer } from 'node:buffer';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const project = 'demo-rockcrab';
const host = process.env.FIRESTORE_EMULATOR_HOST;
if (host !== '127.0.0.1:8080') throw new Error('Run against the local demo emulator.');
const root = `http://${host}/v1/projects/${project}/databases/(default)/documents`;
const token = (uid, provider = 'password') => {
  const encode = value => Buffer.from(JSON.stringify(value)).toString('base64url');
  const now = Math.floor(Date.now() / 1000);
  return `${encode({ alg: 'none', typ: 'JWT' })}.${encode({
    sub: uid, user_id: uid, aud: project, iss: `https://securetoken.google.com/${project}`,
    iat: now, exp: now + 3600, firebase: { sign_in_provider: provider },
  })}.`;
};
const string = value => ({ stringValue: value });
const ref = path => `projects/${project}/databases/(default)/documents/${path}`;
async function request(path, auth, method = 'GET', data) {
  const response = await fetch(`${root}${path}`, {
    method,
    headers: { 'Content-Type': 'application/json', ...(auth ? { Authorization: `Bearer ${auth}` } : {}) },
    body: data && JSON.stringify(data),
  });
  return response.status;
}
const put = (path, auth, fields) => request('/' + path, auth, 'PATCH', { fields });
const admin = token('operator-fixture', 'google.com');
const googleReader = token('reader-fixture', 'google.com');
const collector = token('collector-fixture');
const reader = token('reader-fixture');
assert.equal(await put('scheduleRoles/operator-fixture', 'owner', { role: string('operator') }), 200);
assert.equal(await put('scheduleRoles/collector-fixture', 'owner', { role: string('collector') }), 200);
assert.equal(await put('schedules/demo', 'owner', { title: string('QWER') }), 200);
const path = 'scheduleCandidates/' + 'a'.repeat(64);
const fields = {
  sourceUrl: string('https://namu.wiki/w/QWER/' + encodeURIComponent('공연 및 행사')),
  localDate: string('2027-01-02'),
  title: string('QWER'),
  place: { nullValue: null },
};
const write = (auth, overrides = {}, create = true) => request(':commit', auth, 'POST', {
  writes: [{
    update: { name: ref(path), fields: { ...fields, ...overrides } },
    updateTransforms: [{ fieldPath: 'collectedAt', setToServerValue: 'REQUEST_TIME' }],
    currentDocument: { exists: !create },
  }],
});

assert.equal(await request('/schedules', null), 200, 'existing app can list');
assert.equal(await request('/schedules/demo', null), 200);
assert.equal(await put('schedules/demo', null, { title: string('Changed') }), 403);
assert.equal(await request('/schedules/demo', null, 'DELETE'), 403);
assert.equal(await write(collector), 200, 'collector can create a candidate');
assert.equal(await write(collector, { place: string('New venue') }, false), 200);
assert.equal(await request('/scheduleCandidates', admin), 200, 'operator can list candidates');
assert.equal(await request('/scheduleCandidates', googleReader), 403);
assert.equal(await request('/scheduleCandidates', null), 403);
assert.equal(await request('/' + path, reader), 403);
assert.equal(await request('/' + path, collector), 403);
const unresolvedPath = 'scheduleCandidates/' + 'b'.repeat(64);
const unresolved = {
  update: { name: ref(unresolvedPath), fields: { ...fields,
    localDate: { nullValue: null }, sourceDateText: string('추후 공지') } },
  updateTransforms: [{ fieldPath: 'collectedAt', setToServerValue: 'REQUEST_TIME' }],
};
assert.equal(await request(':commit', reader, 'POST', { writes: [unresolved] }), 403);
assert.equal(await request(':commit', collector, 'POST', { writes: [unresolved] }), 200);
assert.equal(await request('/' + unresolvedPath, admin), 200);
assert.equal(await request('/' + unresolvedPath, null), 403);
assert.equal(await write(reader, {}, false), 403);
assert.equal(await write(collector, { localDate: string('2027-01-03') }, false), 403);
assert.equal(await write(collector, { place: string('x'.repeat(301)) }, false), 403);
assert.equal(await write(collector, { status: string('published') }, false), 403);
assert.equal(await request('/scheduleRoles/collector-fixture', collector), 403);
assert.equal(await put('scheduleRoles/collector-fixture', collector, { role: string('operator') }), 403);
assert.equal(await put('scheduleRoles/reader-fixture', reader, { role: string('operator') }), 403);
assert.equal(await put('schedules/demo', collector, { title: string('QWER') }), 403);
assert.equal(await put('schedules/demo', admin, { title: string('QWER') }), 403);
const reviewPath = 'scheduleReviews/' + 'a'.repeat(64);
const reviewWrite = (state, approver) => ({
    update: { name: ref(reviewPath), fields: {
      title: string('Edited'), localDate: string('2027-01-02'), time: string('19:00'),
      timeZone: string('Asia/Seoul'), place: string('New venue'), sourceUrl: string(''),
      state: string(state), category: string('공연'), members: { arrayValue: { values: [string('Q')] } },
      ...(approver ? { approvedBy: string(approver) } : {}),
    } },
    updateTransforms: [{ fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' }],
});
const commit = (auth, ...writes) => request(':commit', auth, 'POST', { writes });
const autoKey = 'c'.repeat(64);
const autoDate = { timestampValue: '2098-12-31T15:00:00Z' };
const autoTitle = string('QWER 2nd TOUR Singapore');
const autoPlace = string('Theatre');
assert.equal(await commit(collector, {
  update: { name: ref('scheduleCandidates/' + autoKey), fields: {
    ...fields, localDate: string('2099-01-01'), title: autoTitle, place: autoPlace, explicitTbdDate: autoDate,
  } },
  updateTransforms: [{ fieldPath: 'collectedAt', setToServerValue: 'REQUEST_TIME' }],
}), 200);
const automatic = { update: { name: ref('schedules/' + autoKey), fields: {
  title: autoTitle, place: autoPlace, date: autoDate, category: string('공연'), time: string(''),
  timeStatus: string('unspecified'), isAllDay: { booleanValue: false }, shouldNotify: { booleanValue: false },
  members: { arrayValue: {} },
} }, currentDocument: { exists: false } };
assert.equal(await commit(collector, automatic), 403, 'off by default');
assert.equal(await put('scheduleAutomation/publication', 'owner', { enabled: { booleanValue: true } }), 200);
assert.equal(await commit(reader, automatic), 403);
assert.equal(await commit(collector, { ...automatic, update: { ...automatic.update,
  fields: { ...automatic.update.fields, title: string('Unmatched') } } }), 403);
assert.equal(await commit(collector, automatic), 200);
assert.notEqual(await commit(collector, automatic), 200);
assert.equal(await put('schedules/' + autoKey, collector, { title: string('Changed') }), 403);
assert.equal(await request('/schedules/' + autoKey, collector, 'DELETE'), 403);
assert.equal(await commit(collector, { ...automatic, update: { ...automatic.update,
  name: ref('schedules/' + 'd'.repeat(64)) } }), 403, 'requires a matching stored candidate');
const timedKey = 'e'.repeat(64);
const startTime = { timestampValue: '2099-01-01T10:00:00Z' };
const timedCandidate = {
  update: { name: ref('scheduleCandidates/' + timedKey), fields: {
    ...fields, localDate: string('2099-01-01'), title: string('QWER LIVE'), place: autoPlace,
    explicitTimedDate: autoDate, explicitStartAt: startTime, explicitStartKst: string('19:00'),
  } },
  updateTransforms: [{ fieldPath: 'collectedAt', setToServerValue: 'REQUEST_TIME' }],
};
const timed = {
  ...automatic, update: { name: ref('schedules/' + timedKey), fields: {
    ...automatic.update.fields, title: string('QWER LIVE'), timeStatus: string('timed'),
    startTime, time: string('19:00'),
  } },
};
assert.equal(await commit(collector, timedCandidate), 200);
assert.equal(await commit(collector, { ...timed, update: { ...timed.update,
  fields: { ...timed.update.fields, time: string('20:00') } } }), 403);
assert.equal(await commit(collector, timed), 200);
assert.equal(await request('/schedules/' + timedKey, null), 200);
const review = (auth, state = 'held') => commit(auth, reviewWrite(state));
assert.equal(await review(admin), 200);
assert.equal(await review(admin, 'pending'), 200);
assert.equal(await review(admin, 'published'), 403);
assert.equal(await review(reader), 403);
assert.equal(await review(collector), 403);
assert.equal(await request('/' + reviewPath, null), 403);
assert.equal(await request('/' + reviewPath, admin), 200);
const publishedPath = 'schedules/' + 'a'.repeat(64);
const publicWrite = { update: { name: ref(publishedPath), fields: {
  title: string('Edited'), date: { timestampValue: '2027-01-01T15:00:00Z' },
  startTime: { timestampValue: '2027-01-02T10:00:00Z' }, time: string('19:00'),
  place: string('New venue'), category: string('공연'), members: { arrayValue: { values: [string('Q')] } },
  isAllDay: { booleanValue: false }, shouldNotify: { booleanValue: false },
  timeStatus: string('timed'),
} } };
const approval = reviewWrite('published', 'operator-fixture');
assert.equal(await commit(admin, approval), 403);
assert.equal(await commit(admin, publicWrite), 403);
assert.equal(await commit(null, approval, publicWrite), 403);
assert.equal(await commit(reader, approval, publicWrite), 403);
assert.equal(await commit(googleReader, approval, publicWrite), 403);
assert.equal(await commit(collector, approval, publicWrite), 403);
assert.equal(await commit(admin, approval, {
  update: { ...publicWrite.update, fields: { ...publicWrite.update.fields, sourceUrl: fields.sourceUrl } },
}), 403);
assert.equal(await commit(admin, approval, {
  update: { ...publicWrite.update, fields: { ...publicWrite.update.fields, title: string('Different') } },
}), 403);
assert.equal(await request('/' + publishedPath, null), 404);
assert.equal(await commit(admin, approval, publicWrite), 200);
assert.equal(await request('/' + publishedPath, null), 200);
assert.equal(await commit(admin, approval, publicWrite), 403);
assert.equal(await review(admin), 403);
if (process.argv.includes('--collector')) {
  assert.equal(process.env.FIREBASE_AUTH_EMULATOR_HOST, '127.0.0.1:9099');
  const email = 'collector-test@example.test';
  const password = 'local-collector-fixture';
  const account = await fetch('http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo-key', {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email, password, returnSecureToken: true }),
  });
  assert.equal(account.status, 200);
  const { localId } = await account.json();
  assert.equal(await put('scheduleRoles/' + localId, 'owner', { role: string('collector') }), 200);
  const dir = mkdtempSync(join(tmpdir(), 'rockcrab-collector-'));
  try {
    const file = join(dir, 'candidates.json');
    const run = place => {
      writeFileSync(file, JSON.stringify({ schemaVersion: 1, candidates: [{
        id: 'a'.repeat(64), sourceUrl: fields.sourceUrl.stringValue,
        localDate: '2027-01-02', title: 'QWER', place,
        reviewReasons: ['시작 시각 확인'], observations: [],
      }] }));
      const output = execFileSync('python3', ['-B', 'scripts/store_qwer_candidates.py', file, '--emulator'], {
        env: { ...process.env, FIREBASE_PROJECT_ID: project, FIREBASE_WEB_API_KEY: 'demo-key',
          QWER_COLLECTOR_EMAIL: email, QWER_COLLECTOR_PASSWORD: password },
        encoding: 'utf8',
      });
      assert.match(output, /1건/);
    };
    run(null);
    run('Updated venue');
    const read = async path => {
      const response = await fetch(root + '/' + path, { headers: { Authorization: 'Bearer ' + admin } });
      assert.equal(response.status, 200);
      return response.json();
    };
    assert.equal((await read('scheduleCandidates')).documents.length, 2);
    const candidate = (await read(path)).fields;
    assert.equal(candidate.place.stringValue, 'Updated venue');
    assert.equal(candidate.reviewNote.stringValue, '시작 시각 확인');
    assert.equal((await read(reviewPath)).fields.state.stringValue, 'published');
  } finally {
    rmSync(dir, { recursive: true });
  }
  console.log('Collector sign-in, repeated saves, and review preservation passed.');
}
console.log('Firestore candidate, review and publication checks passed.');
