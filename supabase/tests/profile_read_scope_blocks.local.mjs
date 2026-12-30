// Disposable local Supabase integration for reciprocal-block profile privacy.
// It refuses remote URLs and uses only the local anon key plus ephemeral users.
import assert from 'node:assert/strict';
import { randomBytes, randomUUID } from 'node:crypto';

const baseUrl = (process.env.SUPABASE_URL ?? 'http://127.0.0.1:54321').replace(/\/$/, '');
const parsedBaseUrl = new URL(baseUrl);
if (parsedBaseUrl.protocol !== 'http:' || !['127.0.0.1', 'localhost', '[::1]'].includes(parsedBaseUrl.hostname)) {
  throw new Error('This test is local-only and refuses non-loopback SUPABASE_URL values.');
}
const anonKey = process.env.SUPABASE_ANON_KEY;
if (!anonKey) throw new Error('Set SUPABASE_ANON_KEY from local `supabase status` output.');

const headers = (token) => ({
  apikey: anonKey,
  ...(token ? { authorization: `Bearer ${token}` } : {}),
  'content-type': 'application/json',
});
async function request(path, token, body, method = 'POST') {
  const response = await fetch(`${baseUrl}${path}`, {
    method,
    headers: headers(token),
    ...(body === undefined ? {} : { body: JSON.stringify(body) }),
  });
  const text = await response.text();
  let payload = null;
  if (text) { try { payload = JSON.parse(text); } catch { payload = text; } }
  return { response, payload };
}
async function rpc(token, name, args = {}) {
  return request(`/rest/v1/rpc/${name}`, token, args);
}
async function profile(token, userId) {
  return request(`/rest/v1/profiles?select=id&id=eq.${userId}`, token, undefined, 'GET');
}
async function createActiveUser(label, deviceKey) {
  const email = `pearl-block-${label}-${randomUUID()}@example.test`;
  const password = `${randomBytes(32).toString('base64url')}Aa1!`;
  const signup = await request('/auth/v1/signup', null, {
    email, password, data: { display_name: `Block ${label}` },
  });
  assert.equal(signup.response.ok, true, `Local sign-up failed for ${label}: ${JSON.stringify(signup.payload)}`);
  assert.ok(signup.payload?.access_token, 'Local Auth must return an immediate session.');
  const token = signup.payload.access_token;
  const registered = await rpc(token, 'register_my_device_session', {
    p_device_key: deviceKey, p_device_label: 'M18 block scope test', p_platform: 'web',
  });
  assert.equal(registered.response.ok, true, `Could not register ${label} session.`);
  return { id: signup.payload.user.id, token };
}

const deviceKey = randomBytes(32).toString('hex');
const a = await createActiveUser('account-a', deviceKey);
const b = await createActiveUser('account-b', deviceKey);
for (const user of [a, b]) {
  const visible = await rpc(user.token, 'set_my_discoverability', { enabled: true });
  assert.equal(visible.response.ok, true, 'Could not enable test-user discovery.');
}
const conversation = await rpc(a.token, 'create_direct_conversation', { target_user_id: b.id });
assert.equal(conversation.response.ok, true, `Could not create the shared conversation: ${JSON.stringify(conversation.payload)}`);

for (const { blocker, blocked } of [{ blocker: a, blocked: b }, { blocker: b, blocked: a }]) {
  const created = await rpc(blocker.token, 'block_user', { target_user_id: blocked.id });
  assert.equal(created.response.ok, true, 'Could not create test block.');
  const blockerRead = await profile(blocker.token, blocked.id);
  assert.equal(blockerRead.response.ok, true);
  assert.deepEqual(blockerRead.payload, [], 'Blocker must not read the blocked peer profile in a shared chat.');
  const blockedRead = await profile(blocked.token, blocker.id);
  assert.equal(blockedRead.response.ok, true);
  assert.deepEqual(blockedRead.payload, [], 'Blocked peer must not read the blocker profile in a shared chat.');
  const removed = await rpc(blocker.token, 'unblock_user', { target_user_id: blocked.id });
  assert.equal(removed.response.ok, true, 'Could not remove test block.');
}

console.log('PASS: profile reads across an existing shared chat are denied after either participant blocks the other.');
