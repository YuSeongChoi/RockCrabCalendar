const host = process.env.FIRESTORE_EMULATOR_HOST;
const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST;
if (host !== '127.0.0.1:8080' || authHost !== '127.0.0.1:9099') {
  throw new Error('Start both demo emulators before seeding.');
}

const project = 'demo-rockcrab';
async function send(url, method, data, token) {
  const response = await fetch(url, {
    method,
    headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: JSON.stringify(data),
  });
  if (!response.ok) throw new Error(`Demo setup failed: HTTP ${response.status}`);
  return response.json();
}
const user = await send(`http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo-key`, 'POST', {
  email: 'operator@example.test', password: 'local-demo-only', returnSecureToken: true,
});
const root = `http://${host}/v1/projects/${project}/databases/(default)/documents`;
const string = value => ({ stringValue: value });
await send(`${root}/scheduleRoles/${user.localId}`, 'PATCH', { fields: { role: string('operator') } }, 'owner');
await send(`${root}/scheduleCandidates/${'b'.repeat(64)}`, 'PATCH', {
  fields: {
    title: string('QWER 공연 검토 예제'),
    localDate: string('2027-01-02'),
    place: string('예제 공연장'),
    sourceUrl: string('https://namu.wiki/w/QWER/' + encodeURIComponent('공연 및 행사')),
    collectedAt: { timestampValue: new Date().toISOString() },
  },
}, 'owner');
console.log('Demo login: operator@example.test / local-demo-only');
