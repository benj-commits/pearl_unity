// Local-only profile visibility integration for migration 0018.
// Uses the local Supabase anon key and ephemeral Auth users, never a service-role key.
import assert from 'node:assert/strict';
import { randomBytes, randomUUID } from 'node:crypto';

const baseUrl = (process.env.SUPABASE_URL ?? 'http://127.0.0.1:54321').replace(/\/$/, '');
const parsedBaseUrl = new URL(baseUrl);
if (parsedBaseUrl.protocol !== 'http:' || !['127.0.0.1', 'localhost', '[::1]'].includes(parsedBaseUrl.hostname)) {
  throw new Error('This integration script is local-only and refuses non-loopback SUPABASE_URL values.');
}
const anonKey = process.env.SUPABASE_ANON_KEY;
if (!anonKey) throw new Error('Set SUPABASE_ANON_KEY from the local `supabase status` output.');

const headers = (token) => ({
  apikey: anonKey,
  ...(token ? { authorization: `Bearer ${token}` } : {}),
  'content-type': 'application/json',
});
async function request(path, { token, body, method = 'POST', extraHeaders = {} } = {}) {
  return fetch(`${baseUrl}${path}`, {
    method, headers: { ...headers(token), ...extraHeaders },
    ...(body === undefined ? {} : { body: JSON.stringify(body) }),
  });
}
async function readBody(response) {
  const text = await response.text();
  if (!text) return null;
  try { return JSON.parse(text); } catch { return text; }
}
async function signUp(label) {
  const email = `pearl-profile-${label}-${randomUUID()}@example.test`;
  const password = `${randomBytes(32).toString('base64url')}Aa1!`;
  const response = await request('/auth/v1/signup', {
    body: { email, password, data: { display_name: `Scope ${label}` } },
  });
  const payload = await readBody(response);
  assert.equal(response.ok, true, `Local sign-up failed: ${JSON.stringify(payload)}`);
  assert.ok(payload?.access_token, 'Local Auth must return an immediate session.');
  return { email, password, session: payload };
}
async function signIn(email, password) {
  const response = await request('/auth/v1/token?grant_type=password', { body: { email, password } });
  const payload = await readBody(response);
  assert.equal(response.ok, true, `Local sign-in failed: ${JSON.stringify(payload)}`);
  assert.ok(payload?.access_token && payload?.refresh_token, 'Local sign-in must return a full Auth session.');
  return payload;
}
async function rpc(token, name, args = {}) {
  const response = await request(`/rest/v1/rpc/${name}`, { token, body: args });
  return { response, payload: await readBody(response) };
}
async function profile(token, userId) {
  const response = await request(`/rest/v1/profiles?select=id,username,display_name,avatar_path&id=eq.${userId}`, {
    token, method: 'GET',
  });
  return { response, rows: await readBody(response) };
}

const deviceKey = randomBytes(32).toString('hex');
const device = { p_device_key: deviceKey, p_device_label: 'M18 profile scope test', p_platform: 'web' };
const a = await signUp('account-a');
const a1 = a.session;
const registerA1 = await rpc(a1.access_token, 'register_my_device_session', device);
assert.equal(registerA1.response.ok, true, 'Could not register active account A session.');
const activeSelf = await profile(a1.access_token, a1.user.id);
assert.equal(activeSelf.response.ok, true);
assert.equal(activeSelf.rows.length, 1, 'An active session must read its own identity projection.');

const b = await signUp('account-b');
const registerB = await rpc(b.session.access_token, 'register_my_device_session', device);
assert.equal(registerB.response.ok, true, 'Could not register account B.');
const showB = await rpc(b.session.access_token, 'set_my_discoverability', { enabled: true });
assert.equal(showB.response.ok, true, 'Could not enable B discovery.');
const undisclosedDirect = await profile(a1.access_token, b.session.user.id);
assert.equal(undisclosedDirect.response.ok, true);
assert.equal(undisclosedDirect.rows.length, 0, 'Discoverability must not grant direct profile enumeration.');
const discovery = await rpc(a1.access_token, 'search_discoverable_people', { search_term: 'Scope account-b' });
assert.equal(discovery.response.ok, true, 'Bounded discovery search failed.');
assert.ok(discovery.payload.some((row) => row.user_id === b.session.user.id), 'Explicitly discoverable B must appear in bounded search.');
assert.ok(discovery.payload.every((row) => !('email' in row) && !('phone' in row)), 'Discovery must not return email or phone.');

const direct = await rpc(a1.access_token, 'create_direct_conversation', { target_user_id: b.session.user.id });
assert.equal(direct.response.ok, true, `Could not create A-B conversation: ${JSON.stringify(direct.payload)}`);
const hideB = await rpc(b.session.access_token, 'set_my_discoverability', { enabled: false });
assert.equal(hideB.response.ok, true, 'Could not disable B discovery.');
const hiddenSearch = await rpc(a1.access_token, 'search_discoverable_people', { search_term: 'Scope account-b' });
assert.equal(hiddenSearch.response.ok, true);
assert.ok(!hiddenSearch.payload.some((row) => row.user_id === b.session.user.id), 'Hidden B must disappear from discovery.');
const shared = await profile(a1.access_token, b.session.user.id);
assert.equal(shared.response.ok, true);
assert.equal(shared.rows.length, 1, 'Existing chat peers may read the limited identity projection after discovery is disabled.');
const privateColumn = await request(`/rest/v1/profiles?select=id,country_code&id=eq.${b.session.user.id}`, {
  token: b.session.access_token, method: 'GET',
});
assert.equal(privateColumn.ok, false, 'Profile owners must not directly read admin-only country_code.');
const publicHelper = await rpc(a1.access_token, 'profile_shares_conversation_with', { target_user_id: b.session.user.id });
assert.equal(publicHelper.response.ok, false, 'The peer helper must not be exposed as a public RPC.');
const privateHelper = await request('/rest/v1/rpc/profile_shares_conversation_with', {
  token: a1.access_token, body: { target_user_id: b.session.user.id },
  extraHeaders: { 'content-profile': 'pearl_private' },
});
assert.equal(privateHelper.ok, false, 'PostgREST must not expose pearl_private or its membership oracle.');

const a2 = await signIn(a.email, a.password);
const registerA2 = await rpc(a2.access_token, 'register_my_device_session', device);
assert.equal(registerA2.response.ok, true, 'Could not register second A session.');
const revoked = await rpc(a1.access_token, 'revoke_my_other_device_sessions', { p_current_device_key: deviceKey });
assert.equal(revoked.response.ok, true, 'Could not revoke A2 from A1.');
const revokedSelf = await profile(a2.access_token, a1.user.id);
assert.equal(revokedSelf.response.ok, true);
assert.equal(revokedSelf.rows.length, 0, 'A revoked session must not read even its own profile.');

const a3 = await signIn(a.email, a.password);
const unregisteredSelf = await profile(a3.access_token, a1.user.id);
assert.equal(unregisteredSelf.response.ok, true);
assert.equal(unregisteredSelf.rows.length, 0, 'An unregistered Auth session must not read even its own profile.');
const registerA3 = await rpc(a3.access_token, 'register_my_device_session', device);
assert.equal(registerA3.response.ok, true, 'A fresh session must register independently.');
const reactivatedSelf = await profile(a3.access_token, a1.user.id);
assert.equal(reactivatedSelf.response.ok, true);
assert.equal(reactivatedSelf.rows.length, 1, 'A newly registered active session may read its own profile.');

console.log('PASS: direct profile scope, bounded discovery, hidden-peer profile access, private helper exposure, active/unregistered/revoked session behavior.');
