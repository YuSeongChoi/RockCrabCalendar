const REPO = 'YuSeongChoi/RockCrabCalendar';
const API = 'https://api.github.com/repos/' + REPO + '/actions';
const ADMIN = 'https://yuseongchoi.github.io/RockCrabCalendar/admin/';
const ACTIONS = 'https://github.com/' + REPO + '/actions/workflows/qwer-schedule-review.yml';
const HEX = /^[a-f0-9]{64}$/;
const DELAY_LOG_MINUTE = 11 * 60;
const DELAY_MAIL_MINUTE = 18 * 60;

function scheduledResult(day, minute, runs) {
  const start = Date.parse(day + 'T10:18:00+09:00');
  const end = Date.parse(day + 'T00:00:00+09:00') + 86400000;
  const run = runs.find(r => r.event === 'schedule' && r.head_branch === 'main'
    && Date.parse(r.created_at) >= start && Date.parse(r.created_at) < end);
  if (!run) return { kind: minute >= DELAY_LOG_MINUTE ? 'missing' : 'waiting' };
  if (run.status !== 'completed') return { kind: minute >= DELAY_LOG_MINUTE ? 'delayed' : 'waiting', run };
  return { kind: run.conclusion === 'success' ? 'success' : 'failed', run };
}

function reviewChanges(payload, props) {
  const hashes = payload.fingerprints;
  if (payload.schemaVersion !== 1 || !hashes || typeof hashes !== 'object' || Array.isArray(hashes)
      || Object.keys(hashes).length > 100) throw new Error('Invalid notification payload');
  const changes = { added: 0, updated: 0 };
  for (const [id, hash] of Object.entries(hashes)) {
    if (!HEX.test(id) || typeof hash !== 'string' || !HEX.test(hash)) throw new Error('Invalid fingerprint');
    const old = props['candidate:' + id]?.split(':')[1];
    if (!old) changes.added++;
    else if (hash !== old) changes.updated++;
  }
  return changes;
}

function github(path, token) {
  return UrlFetchApp.fetch(API + path, {
    headers: { Authorization: 'Bearer ' + token, Accept: 'application/vnd.github+json' },
    followRedirects: false, muteHttpExceptions: true,
  });
}

function githubJson(path, token) {
  const response = github(path, token);
  if (response.getResponseCode() !== 200) throw new Error('GitHub API lookup failed');
  return JSON.parse(response.getContentText());
}

function readFingerprints(runId, token) {
  if (!Number.isSafeInteger(runId)) throw new Error('Invalid run ID');
  const listing = githubJson('/runs/' + runId + '/artifacts?name=qwer-notification', token);
  const artifact = listing.artifacts.find(item => item.name === 'qwer-notification' && !item.expired);
  if (!artifact || !Number.isSafeInteger(artifact.id) || artifact.size_in_bytes > 65536) {
    throw new Error('Review artifact unavailable');
  }
  const response = github('/artifacts/' + artifact.id + '/zip', token);
  const url = Object.entries(response.getHeaders()).find(([key]) => key.toLowerCase() === 'location')?.[1];
  if (response.getResponseCode() !== 302 || typeof url !== 'string' || !url.startsWith('https://')) {
    throw new Error('Invalid artifact redirect');
  }
  // The signed archive request must not carry the GitHub token.
  const file = Utilities.unzip(UrlFetchApp.fetch(url).getBlob())
    .find(entry => entry.getName() === 'qwer-notification.json');
  if (!file) throw new Error('Missing notification report');
  return JSON.parse(file.getDataAsString('UTF-8'));
}

function checkQwerSchedule() {
  const lock = LockService.getScriptLock();
  if (!lock.tryLock(1000)) return;
  try {
    const store = PropertiesService.getScriptProperties();
    const props = store.getProperties();
    if (props.QWER_MAIL_ENABLED !== 'true') return;
    const token = props.QWER_GITHUB_TOKEN;
    const recipient = props.QWER_ALERT_EMAIL;
    if (!token || !/^[^\s,;@]+@[^\s,;@]+\.[^\s,;@]+$/.test(recipient || '')) {
      throw new Error('Configure token and exactly one recipient');
    }
    const now = new Date();
    const day = Utilities.formatDate(now, 'Asia/Seoul', 'yyyy-MM-dd');
    const minute = Number(Utilities.formatDate(now, 'Asia/Seoul', 'HH')) * 60
      + Number(Utilities.formatDate(now, 'Asia/Seoul', 'mm'));
    if (minute < 618 || props.qwerProcessedDay === day) return;
    const send = (subject, body) => {
      if (MailApp.getRemainingDailyQuota() < 1) throw new Error('Mail quota exhausted');
      MailApp.sendEmail(recipient, '[QWER] ' + subject, body);
    };
    const alert = (kind, message, link = ACTIONS) => {
      const key = 'qwerAlert:' + kind;
      if (props[key] === day) return;
      send(message, day + ' KST\n' + message + '\n' + link);
      store.setProperty(key, day);
    };
    let result;
    try {
      const query = '/workflows/qwer-schedule-review.yml/runs?event=schedule&branch=main&per_page=10';
      result = scheduledResult(day, minute, githubJson(query, token).workflow_runs);
    } catch {
      return alert('monitor', '예약 상태를 조회하지 못했습니다');
    }
    if (result.kind === 'waiting') return;
    if (result.kind === 'missing' || result.kind === 'delayed') {
      if (props.qwerDelayLoggedDay !== day) {
        console.log(day + ' KST: 예약 수집 지연 (' + result.kind + ')');
        store.setProperty('qwerDelayLoggedDay', day);
      }
      if (minute < DELAY_MAIL_MINUTE) return;
      return alert('overdue', result.kind === 'missing'
        ? '18시 기준 아직 실행 확인 안 됨'
        : '18시 기준 예약 수집 미완료');
    }
    if (result.kind === 'failed') {
      return alert('failed', '예약 수집 실패 또는 취소', 'https://github.com/' + REPO + '/actions/runs/' + result.run.id);
    }
    let payload, changes;
    try {
      payload = readFingerprints(result.run.id, token);
      changes = reviewChanges(payload, props);
    } catch {
      return alert('report', '수집은 성공했지만 검토 결과를 확인하지 못했습니다');
    }
    if (changes.added || changes.updated) {
      send('검토 필요 ' + (changes.added + changes.updated) + '건',
        '새 후보 ' + changes.added + '건 / 사유 변경 ' + changes.updated + '건\n\n관리자 웹: ' + ADMIN);
    }
    const state = Object.fromEntries(Object.entries(props).filter(([key]) => key.startsWith('candidate:')));
    for (const [id, hash] of Object.entries(payload.fingerprints)) state['candidate:' + id] = day + ':' + hash;
    for (const [key] of Object.entries(state).sort((a, b) => b[1].localeCompare(a[1])).slice(500)) {
      store.deleteProperty(key);
      delete state[key];
    }
    store.setProperties({ ...state, qwerProcessedDay: day });
  } finally {
    lock.releaseLock();
  }
}

function installQwerTrigger() {
  if (!ScriptApp.getProjectTriggers().some(t => t.getHandlerFunction() === 'checkQwerSchedule')) {
    ScriptApp.newTrigger('checkQwerSchedule').timeBased().everyMinutes(15).create();
  }
}

function previewQwerMail() {
  const token = PropertiesService.getScriptProperties().getProperty('QWER_GITHUB_TOKEN');
  if (!token) throw new Error('Configure the GitHub read token first');
  const now = new Date();
  const day = Utilities.formatDate(now, 'Asia/Seoul', 'yyyy-MM-dd');
  const minute = Number(Utilities.formatDate(now, 'Asia/Seoul', 'HH')) * 60
    + Number(Utilities.formatDate(now, 'Asia/Seoul', 'mm'));
  const query = '/workflows/qwer-schedule-review.yml/runs?event=schedule&branch=main&per_page=10';
  const runs = githubJson(query, token).workflow_runs;
  const result = scheduledResult(day, minute, runs);
  console.log('Scheduled run status: ' + result.kind);
  const run = result.kind === 'success' ? result.run : runs.find(r =>
    r.event === 'schedule' && r.head_branch === 'main' && r.status === 'completed'
      && r.conclusion === 'success' && Date.now() - Date.parse(r.created_at) < 86400000
      && Date.parse(r.created_at) <= Date.now());
  if (run) {
    if (result.kind !== 'success') console.log('Checking the latest successful run for preview only.');
    console.log(reviewChanges(readFingerprints(run.id, token),
      PropertiesService.getScriptProperties().getProperties()));
  }
}
