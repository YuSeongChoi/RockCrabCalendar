import { isExistingCandidate, legacyDocumentId, previewPublication, publicationFields } from './publication.mjs';

const sdk = 'https://www.gstatic.com/firebasejs/13.4.0/';
const $ = id => document.getElementById(id);
const login = $('login');
const googleLogin = $('google-login');
const review = $('review');
const report = message => { $('status').textContent = message; };
function reportReview(message = '') {
  const status = $('review-status');
  status.hidden = !message;
  status.textContent = message;
}
const fields = ['title', 'localDate', 'time', 'timeZone', 'place', 'sourceUrl'];
const labels = { pending: '검토 대기', held: '보류', published: '발행 완료' };

async function start() {
  const local = ['localhost', '127.0.0.1'].includes(location.hostname);
  const config = local ? { projectId: 'demo-rockcrab', apiKey: 'demo-key' }
    : await loadProductionConfig();

  const [appSdk, authSdk, dbSdk] = await Promise.all([
    import(sdk + 'firebase-app.js'), import(sdk + 'firebase-auth.js'),
    import(sdk + 'firebase-firestore.js'),
  ]);
  const app = appSdk.initializeApp(config);
  const auth = authSdk.getAuth(app);
  if (local) authSdk.connectAuthEmulator(auth, 'http://127.0.0.1:9099', { disableWarnings: true });
  await authSdk.setPersistence(auth, authSdk.browserSessionPersistence);
  const db = dbSdk.getFirestore(app);
  if (local) dbSdk.connectFirestoreEmulator(db, '127.0.0.1', 8080);

  let records = [];
  let existingSchedules = null;
  let selected = null;
  let generation = 0;
  let saving = false;

  function select(record) {
    reportReview();
    selected = record;
    review.hidden = !record;
    if (record) {
      const data = record.review ?? record.original;
      for (const key of fields) review.elements[key].value = data[key] ?? '';
      if (!record.review) review.elements.sourceUrl.value = '';
      review.elements.officialVerified.checked = data.officialVerified === true;
      review.elements.category.value = data.category ?? '공연';
      for (const input of review.querySelectorAll('[name="member"]')) {
        input.checked = data.members?.includes(input.value) ?? false;
      }
      $('original').textContent = [record.original.localDate ?? record.original.sourceDateText ?? '날짜 미정',
        record.original.title, record.original.place || '장소 미정'].join(' / ');
      $('review-note').textContent = record.original.reviewNote ?? '';
      $('review-note').hidden = !record.original.reviewNote;
      const link = $('source');
      const url = record.original.sourceUrl;
      link.hidden = typeof url !== 'string' || !url.startsWith('https://namu.wiki/w/');
      if (link.hidden) link.removeAttribute('href');
      else link.href = url;
      for (const control of review.elements) control.disabled = record.review?.state === 'published';
    }
    render();
  }

  function render() {
    const filter = $('filter').value;
    const visible = records.filter(record => {
      const state = record.review?.state ?? 'pending';
      if (filter === 'preview') return previewPublication(record, existingSchedules) === '';
      if (filter === 'unresolved') return state === 'pending' && !(record.review?.localDate || record.original.localDate);
      return filter === 'all' || filter === state;
    });
    $('candidates').replaceChildren(...visible.map(record => {
      const item = document.createElement('li');
      const button = document.createElement('button');
      const detail = document.createElement('small');
      button.type = 'button';
      button.disabled = saving;
      button.setAttribute('aria-pressed', String(selected?.id === record.id));
      button.textContent = record.review?.title ?? record.original.title;
      detail.textContent = [record.review?.localDate || record.original.localDate || record.original.sourceDateText || '날짜 미정',
        (!record.review && record.original.reviewNote?.split(' / ')[0])
          || previewPublication(record, existingSchedules) || '자동 발행 미리보기'].join(' / ');
      button.append(detail);
      button.addEventListener('click', () => select(record));
      item.append(button);
      return item;
    }));
    if (!visible.length) {
      const empty = document.createElement('li');
      empty.textContent = '해당 상태의 후보가 없습니다.';
      $('candidates').append(empty);
    }
  }

  async function refresh() {
    const version = ++generation;
    const uid = auth.currentUser?.uid;
    if (!uid) return;
    $('workspace').hidden = true;
    select(null);
    records = [];
    existingSchedules = null;
    render();
    report('후보를 불러오는 중입니다.');
    try {
      const [source, drafts] = await Promise.all([
        dbSdk.getDocsFromServer(dbSdk.collection(db, 'scheduleCandidates')),
        dbSdk.getDocsFromServer(dbSdk.collection(db, 'scheduleReviews')),
      ]);
      if (version !== generation || uid !== auth.currentUser?.uid) return;
      const published = await dbSdk.getDocsFromServer(dbSdk.query(dbSdk.collection(db, 'schedules'),
        dbSdk.limit(501))).catch(() => null);
      if (version !== generation || uid !== auth.currentUser?.uid) return;
      existingSchedules = published && published.size <= 500 ? published.docs.map(entry => {
        const data = entry.data();
        return { id: entry.id, title: data.title, place: data.place, date: data.date?.toDate?.() };
      }) : null;
      const byId = new Map(drafts.docs.map(entry => [entry.id, entry.data()]));
      records = source.docs.map(entry => ({
        id: entry.id, original: entry.data(), review: byId.get(entry.id),
      })).filter(record => !isExistingCandidate(record, existingSchedules))
        .sort((a, b) => (a.original.localDate ?? '').localeCompare(b.original.localDate ?? ''));
      $('workspace').hidden = false;
      report(`후보 ${records.length}건`);
      render();
    } catch (error) {
      if (version !== generation) return;
      report(error.code === 'permission-denied' ? '운영자 권한이 없습니다.' : '후보를 불러오지 못했습니다. 다시 로그인해 주세요.');
    }
  }

  if (local) login.addEventListener('submit', async event => {
    event.preventDefault();
    const button = event.submitter;
    button.disabled = true;
    report('로그인 중입니다.');
    try {
      await authSdk.signInWithEmailAndPassword(auth, login.elements.email.value.trim(), login.elements.password.value);
    } catch {
      report('로그인에 실패했습니다. 계정 정보를 확인해 주세요.');
    } finally {
      login.elements.password.value = '';
      button.disabled = false;
    }
  });
  if (local) {
    login.querySelector('button').disabled = false;
  } else {
    googleLogin.addEventListener('click', async () => {
      googleLogin.disabled = true;
      report('Google에 로그인하는 중입니다.');
      try {
        const provider = new authSdk.GoogleAuthProvider();
        provider.setCustomParameters({ prompt: 'select_account' });
        await authSdk.signInWithPopup(auth, provider);
      } catch (error) {
        report(error.code === 'auth/popup-blocked' ? '이 사이트의 팝업을 허용하고 다시 시도해 주세요.'
          : error.code === 'auth/popup-closed-by-user' ? 'Google 로그인 창이 닫혔습니다.'
          : 'Google 로그인에 실패했습니다. 잠시 후 다시 시도해 주세요.');
      } finally {
        googleLogin.disabled = false;
      }
    });
    googleLogin.disabled = false;
  }
  $('logout').addEventListener('click', () => authSdk.signOut(auth).catch(() => report('로그아웃에 실패했습니다.')));
  $('refresh').addEventListener('click', refresh);
  $('filter').addEventListener('change', () => select(null));
  review.addEventListener('input', event => {
    reportReview();
    if (event.target !== review.elements.officialVerified) review.elements.officialVerified.checked = false;
  });
  review.addEventListener('invalid', event => {
    const label = event.target.labels?.[0]?.textContent.trim();
    reportReview(label ? `${label} 입력을 확인해 주세요.` : '입력값을 확인해 주세요.');
  }, true);

  review.addEventListener('submit', async event => {
    event.preventDefault();
    if (!selected || saving || !event.submitter) return;
    const record = selected;
    const uid = auth.currentUser?.uid;
    const data = Object.fromEntries(fields.map(key => [key, review.elements[key].value.trim()]));
    data.category = review.elements.category.value;
    data.members = new FormData(review).getAll('member');
    data.state = event.submitter.value;
    if (review.elements.officialVerified.checked) data.officialVerified = true;
    if (data.state === 'published' && !data.members.length) {
      reportReview('참여 멤버를 한 명 이상 선택해야 발행할 수 있습니다.');
      review.querySelector('[name="member"]').focus();
      return;
    }
    if (!data.title || (data.sourceUrl && !data.sourceUrl.startsWith('https://'))) {
      reportReview('행사명과 HTTPS 공식 출처 주소를 확인해 주세요.');
      return;
    }
    if (data.time || data.timeZone) {
      try {
        if (!data.timeZone) throw new Error('missing zone');
        new Intl.DateTimeFormat('ko', { timeZone: data.timeZone });
      } catch {
        reportReview('유효한 시간대를 입력해 주세요. 예: Asia/Seoul');
        return;
      }
    }
    saving = true;
    reportReview(data.state === 'published' ? '공개 일정에 발행하는 중입니다.' : '검토 내용을 저장하는 중입니다.');
    for (const control of [...review.elements, $('filter'), $('refresh')]) control.disabled = true;
    render();
    try {
      const draft = dbSdk.doc(db, 'scheduleReviews', record.id);
      if (data.state === 'published') {
        const fields = publicationFields(data);
        const publicDoc = dbSdk.doc(db, 'schedules', record.id);
        const legacyDoc = dbSdk.doc(db, 'schedules', await legacyDocumentId(fields));
        await dbSdk.runTransaction(db, async tx => {
          const [existing, published, legacy] = await Promise.all([
            tx.get(draft), tx.get(publicDoc), tx.get(legacyDoc),
          ]);
          if (existing.data()?.state === 'published') return;
          if (published.exists() || legacy.exists()) throw new Error('이미 일치하는 공용 일정이 있습니다.');
          tx.set(draft, { ...data, approvedBy: uid, updatedAt: dbSdk.serverTimestamp() });
          tx.set(publicDoc, fields);
        });
      } else {
        await dbSdk.setDoc(draft, { ...data, updatedAt: dbSdk.serverTimestamp() });
      }
      if (uid !== auth.currentUser?.uid) return;
      if (data.state === 'published') {
        await refresh();
        if (uid === auth.currentUser?.uid) report('공용 일정으로 발행했습니다.');
        return;
      }
      record.review = data;
      select(null);
      report(data.state === 'held' ? '보류했습니다.' : '검토 내용을 저장했습니다.');
    } catch (error) {
      if (uid === auth.currentUser?.uid) reportReview(error.code
        ? '저장하지 못했습니다. 입력값과 권한을 확인해 주세요.' : error.message);
    } finally {
      saving = false;
      for (const control of [...review.elements, $('filter'), $('refresh')]) control.disabled = false;
      render();
    }
  });

  authSdk.onAuthStateChanged(auth, user => {
    generation++;
    login.hidden = !local || !!user;
    googleLogin.hidden = local || !!user;
    $('logout').hidden = !user;
    $('workspace').hidden = true;
    records = [];
    existingSchedules = null;
    select(null);
    report('');
    if (user) refresh();
  });
}

async function loadProductionConfig() {
  if (location.protocol !== 'https:') {
    throw new Error('로컬 데모 주소 또는 HTTPS 관리자 주소에서 열어 주세요.');
  }
  const response = await fetch('./firebase-config.json', { cache: 'no-store' });
  if (!response.ok) throw new Error('운영 Firebase 웹 설정을 읽을 수 없습니다.');
  const { apiKey, appId, authDomain, projectId } = await response.json();
  if (!apiKey || !appId || projectId !== 'rockcrabcalendar-9e261'
      || authDomain !== 'rockcrabcalendar-9e261.firebaseapp.com') {
    throw new Error('RockCrabCalendar 운영 Firebase 웹 설정을 확인해 주세요.');
  }
  return { apiKey, appId, authDomain, projectId };
}

start().catch(error => {
  login.hidden = true;
  googleLogin.hidden = true;
  report(error.message || '관리자 웹을 시작하지 못했습니다.');
});
