import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import vm from 'node:vm';

const code = readFileSync(new URL('./qwer_review_mail.gs', import.meta.url), 'utf8');
const day = '2026-12-11';
const id = 'a'.repeat(64);
const hash = 'b'.repeat(64);
const run = { id: 123, event: 'schedule', head_branch: 'main', created_at: day + 'T01:20:00Z',
  status: 'completed', conclusion: 'success' };

function fixture({ runs = [run], hour = '11', previous = {}, fingerprints = { [id]: hash }, enabled = true } = {}) {
  const state = { ...previous, QWER_MAIL_ENABLED: String(enabled), QWER_GITHUB_TOKEN: 'fixture',
    QWER_ALERT_EMAIL: 'operator@example.test' };
  const mail = [];
  const requests = [];
  const response = (payload, status = 200) => ({
    getResponseCode: () => status, getContentText: () => JSON.stringify(payload),
    getHeaders: () => ({ Location: 'https://example.test/archive' }), getBlob: () => ({}),
  });
  const ctx = vm.createContext({
    LockService: { getScriptLock: () => ({ tryLock: () => true, releaseLock() {} }) },
    PropertiesService: { getScriptProperties: () => ({
      getProperties: () => ({ ...state }), setProperty: (key, value) => { state[key] = value; },
      setProperties: values => Object.assign(state, values), deleteProperty: key => delete state[key],
    }) },
    UrlFetchApp: { fetch: (url, options) => {
      requests.push(url);
      if (url === 'https://example.test/archive') {
        assert.equal(options, undefined);
        return response({});
      }
      if (url.endsWith('/zip')) return response({}, 302);
      if (url.includes('/artifacts?')) return response({ artifacts: [{ id: 456, name: 'qwer-notification', size_in_bytes: 100 }] });
      return response({ workflow_runs: runs });
    } },
    Utilities: {
      formatDate: (_now, _zone, format) => ({ 'yyyy-MM-dd': day, HH: hour, mm: '30' })[format],
      unzip: () => [{ getName: () => 'qwer-notification.json',
        getDataAsString: () => JSON.stringify({ schemaVersion: 1, fingerprints }) }],
    },
    MailApp: { getRemainingDailyQuota: () => 100, sendEmail: (...args) => mail.push(args) },
  });
  vm.runInContext(code, ctx);
  return { mail, requests, check: () => vm.runInContext('checkQwerSchedule()', ctx) };
}

test('disabled and waiting do not email; manual runs do not satisfy the schedule', () => {
  const disabled = fixture({ enabled: false });
  disabled.check();
  assert.equal(disabled.requests.length, 0);
  const waiting = fixture({ hour: '10', runs: [] });
  waiting.check();
  assert.equal(waiting.mail.length, 0);
  const missing = fixture({ runs: [{ ...run, event: 'workflow_dispatch' }] });
  missing.check();
  missing.check();
  assert.equal(missing.mail.length, 1);
  assert.match(missing.mail[0][1], /아직 실행 확인 안 됨/);
});

test('failed and delayed runs are not mistaken for success', () => {
  for (const [variant, expected] of [[{ conclusion: 'failure' }, /실패/], [{ status: 'in_progress' }, /미완료/]]) {
    const f = fixture({ runs: [{ ...run, ...variant }] });
    f.check();
    f.check();
    assert.equal(f.mail.length, 1);
    assert.match(f.mail[0][1], expected);
  }
});

test('only new or changed fingerprints email the operator once with an admin link', () => {
  const key = 'candidate:' + id;
  for (const [previous, expected] of [[{}, /새 후보 1건/], [{ [key]: '2026-12-10:' + 'c'.repeat(64) }, /사유 변경 1건/]]) {
    const f = fixture({ previous });
    f.check();
    f.check();
    assert.equal(f.mail.length, 1);
    assert.match(f.mail[0][2], expected);
    assert.match(f.mail[0][2], /RockCrabCalendar\/admin\//);
  }
  for (const f of [fixture({ previous: { [key]: '2026-12-10:' + hash } }), fixture({ fingerprints: {} })]) {
    f.check();
    assert.equal(f.mail.length, 0);
  }
});
