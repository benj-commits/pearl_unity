// Local-only integration test for migration 0012.
// Uses the public anon key and ephemeral Auth users created on the local stack.
// No service-role key, remote URL, credentials, or external project is required.
import assert from 'node:assert/strict';
import { randomBytes, randomUUID } from 'node:crypto';

const baseUrl = (process.env.SUPABASE_URL ?? 'http://127.0.0.1:54321').replace(/\/$/, '');
const parsedBaseUrl = new URL(baseUrl);
if (parsedBaseUrl.protocol !== 'http:' || !['127.0.0.1', 'localhost', '[::1]'].includes(parsedBaseUrl.hostname)) {
  throw new Error('This integration script is local-only and refuses non-loopback SUPABASE_URL values.');
}
const anonKey = process.env.SUPABASE_ANON_KEY;
if (!anonKey) {
  throw new Error('Set SUPABASE_ANON_KEY from the local `supabase status` output. Do not use a production key.');
}

const headers = (token) => ({
  apikey: anonKey,
  ...(token ? { authorization: `Bearer ${token}` } : {}),
  'content-type': 'application/json',
});

async function request(path, { token, body, method = 'POST' } = {}) {
  return fetch(`${baseUrl}${path}`, {
    method,
    headers: headers(token),
    ...(body === undefined ? {} : { body: JSON.stringify(body) }),
  });
}

async function bodyOrText(response) {
  const text = await response.text();
  if (!text) return null;
  try { return JSON.parse(text); } catch { return text; }
}

async function signUp(label) {
  const suffix = randomUUID();
  const email = `pearl-m13-${label}-${suffix}@example.test`;
  const password = randomBytes(32).toString('base64url') + 'Aa1!';
  const response = await request('/auth/v1/signup', {
    body: { email, password, data: { display_name: `M13 ${label}` } },
  });
  const payload = await bodyOrText(response);
  assert.equal(response.ok, true, `Local sign-up failed: ${JSON.stringify(payload)}`);
  assert.ok(payload?.access_token, 'Local Auth must return an immediate session. Enable local email auto-confirm for this test.');
  return { email, password, session: payload };
}

async function signIn(email, password) {
  const response = await request('/auth/v1/token?grant_type=password', {
    body: { email, password },
  });
  const payload = await bodyOrText(response);
  assert.equal(response.ok, true, `Local sign-in failed: ${JSON.stringify(payload)}`);
  assert.ok(payload?.access_token && payload?.refresh_token, 'Password sign-in did not return a full session.');
  return payload;
}

function sessionId(token) {
  const payload = JSON.parse(Buffer.from(token.split('.')[1], 'base64url').toString('utf8'));
  assert.equal(typeof payload.session_id, 'string', 'Expected a UUID session_id claim in the local Auth JWT.');
  return payload.session_id;
}

async function rpc(token, name, args = {}) {
  const response = await request(`/rest/v1/rpc/${name}`, { token, body: args });
  const payload = await bodyOrText(response);
  return { response, payload };
}

async function expectDenied(token, label) {
  const { response, payload } = await rpc(token, 'set_my_presence', { online: true });
  assert.equal(response.ok, false, `${label} unexpectedly succeeded`);
  assert.ok(response.status === 401 || response.status === 403,
    `${label} returned unexpected HTTP ${response.status}: ${JSON.stringify(payload)}`);
}

const installationKey = randomBytes(32).toString('hex');
const platform = 'web';
const label = 'M13 local integration installation';

// Sign-up immediately creates Auth session A1. Before registration, protected RPCs fail closed.
const accountA = await signUp('account-a');
const a1 = accountA.session;
await expectDenied(a1.access_token, 'unregistered sign-up session');
const registeredA1 = await rpc(a1.access_token, 'register_my_device_session', {
  p_device_key: installationKey, p_device_label: label, p_platform: platform,
});
assert.equal(registeredA1.response.ok, true, `Registration A1 failed: ${JSON.stringify(registeredA1.payload)}`);

// A second password sign-in on the same simulated installation creates A2.
const a2 = await signIn(accountA.email, accountA.password);
assert.notEqual(sessionId(a1.access_token), sessionId(a2.access_token), 'Two sign-ins must have distinct Auth session IDs.');
const registeredA2 = await rpc(a2.access_token, 'register_my_device_session', {
  p_device_key: installationKey, p_device_label: label, p_platform: platform,
});
assert.equal(registeredA2.response.ok, true, `Registration A2 failed: ${JSON.stringify(registeredA2.payload)}`);

const a1List = await rpc(a1.access_token, 'list_my_device_sessions');
assert.equal(a1List.response.ok, true, 'A1 should list its account sessions.');
assert.equal(a1List.payload.length, 2, 'Two Auth sessions on one installation must produce two registry rows.');
assert.equal(a1List.payload.filter((row) => row.is_current === true).length, 1, 'Exactly one row is current for A1.');

// Revoke A2 in Pearl Unity without signing it out in GoTrue. Its refresh token
// can remain valid, but registry-gated database work must fail.
const revoked = await rpc(a1.access_token, 'revoke_my_other_device_sessions', {
  p_current_device_key: installationKey,
});
assert.equal(revoked.response.ok, true, `Revoke-others failed: ${JSON.stringify(revoked.payload)}`);
await expectDenied(a2.access_token, 'revoked A2 stale access token');
const reRegisterA2 = await rpc(a2.access_token, 'register_my_device_session', {
  p_device_key: installationKey, p_device_label: label, p_platform: platform,
});
assert.equal(reRegisterA2.response.ok, false,
  'A revoked Auth session must not clear its registry revocation by registering again.');

const refresh = await request('/auth/v1/token?grant_type=refresh_token', {
  body: { refresh_token: a2.refresh_token },
});
const refreshedA2 = await bodyOrText(refresh);
assert.equal(refresh.ok, true,
  `This implementation revokes Pearl registry access, not GoTrue refresh sessions: ${JSON.stringify(refreshedA2)}`);
await expectDenied(refreshedA2.access_token, 'refreshed A2 JWT after Pearl registry revocation');

// A fresh sign-in on the same installation is a new Auth session and can register separately.
const a3 = await signIn(accountA.email, accountA.password);
assert.notEqual(sessionId(a1.access_token), sessionId(a3.access_token));
assert.notEqual(sessionId(a2.access_token), sessionId(a3.access_token));
const registeredA3 = await rpc(a3.access_token, 'register_my_device_session', {
  p_device_key: installationKey, p_device_label: label, p_platform: platform,
});
assert.equal(registeredA3.response.ok, true, `Fresh session A3 registration failed: ${JSON.stringify(registeredA3.payload)}`);
const a3List = await rpc(a3.access_token, 'list_my_device_sessions');
assert.equal(a3List.payload.length, 3, 'A1, revoked A2 and fresh A3 are independently represented.');
assert.equal(a3List.payload.filter((row) => row.is_current === true).length, 1, 'Exactly one row is current for A3.');
const a3Protected = await rpc(a3.access_token, 'set_my_presence', { online: true });
assert.equal(a3Protected.response.ok, true, 'Freshly registered A3 should be allowed.');

// Model AuthRepository.signOut(): mark this session, then invalidate its Auth session.
await rpc(a3.access_token, 'revoke_my_current_device_session', { p_device_key: installationKey });
const logoutA3 = await request('/auth/v1/logout?scope=local', { token: a3.access_token, body: {} });
assert.ok(logoutA3.ok || logoutA3.status === 204, `Local Auth logout failed (${logoutA3.status}).`);
await expectDenied(a3.access_token, 'A3 stale JWT after local Auth sign-out');

// Switching accounts on the same installation key must not expose A's registry to B.
const accountB = await signUp('account-b');
const registeredB = await rpc(accountB.session.access_token, 'register_my_device_session', {
  p_device_key: installationKey, p_device_label: label, p_platform: platform,
});
assert.equal(registeredB.response.ok, true, `Account B registration failed: ${JSON.stringify(registeredB.payload)}`);
const bList = await rpc(accountB.session.access_token, 'list_my_device_sessions');
assert.equal(bList.response.ok, true);
assert.equal(bList.payload.length, 1, 'Account B sees only its own Auth session row.');
assert.equal(bList.payload[0].is_current, true);

// Exercise an existing conversation, direct message RLS and Storage policies.
const profilePatch = await request(`/rest/v1/profiles?id=eq.${accountB.session.user.id}`, {
  token: accountB.session.access_token, method: 'PATCH', body: { is_discoverable: true },
});
assert.equal(profilePatch.ok, true, `Account B profile setup failed (${profilePatch.status}).`);
const createdConversation = await rpc(a1.access_token, 'create_direct_conversation', {
  target_user_id: accountB.session.user.id,
});
assert.equal(createdConversation.response.ok, true, `Direct conversation creation failed: ${JSON.stringify(createdConversation.payload)}`);
const conversationId = createdConversation.payload;
const messageId = randomUUID();
const insertedMessage = await request('/rest/v1/messages', {
  token: a1.access_token, method: 'POST',
  body: { id: messageId, conversation_id: conversationId, sender_id: accountA.session.user.id, body: 'local M13 session gate check', message_type: 'text' },
});
assert.equal(insertedMessage.ok, true, `Active A1 message insert failed (${insertedMessage.status}).`);

const bRead = await request(`/rest/v1/messages?select=id,body&conversation_id=eq.${conversationId}`, {
  token: accountB.session.access_token, method: 'GET',
});
const bMessages = await bodyOrText(bRead);
assert.equal(bRead.ok, true, 'Active member B can read the direct message.');
assert.equal(bMessages.length, 1, 'Active member B sees the test message.');

const revokedA2Read = await request(`/rest/v1/messages?select=id,body&conversation_id=eq.${conversationId}`, {
  token: refreshedA2.access_token, method: 'GET',
});
const revokedA2Messages = await bodyOrText(revokedA2Read);
assert.equal(revokedA2Read.ok, true, 'PostgREST returns a filtered result for SELECT.');
assert.equal(revokedA2Messages.length, 0, 'Revoked A2 cannot read messages despite its refreshed JWT.');

const mediaPath = `${conversationId}/${accountA.session.user.id}/m13-session-gate.txt`;
const upload = await fetch(`${baseUrl}/storage/v1/object/pearl-message-media/${mediaPath}`, {
  method: 'POST',
  headers: { ...headers(a1.access_token), 'content-type': 'text/plain', 'x-upsert': 'true' },
  body: 'local test attachment',
});
assert.equal(upload.ok, true, `Active A1 Storage upload failed (${upload.status}).`);
const signedResponse = await request(`/storage/v1/object/sign/pearl-message-media/${mediaPath}`, {
  token: a1.access_token, body: { expiresIn: 300 },
});
const signedPayload = await bodyOrText(signedResponse);
assert.equal(signedResponse.ok, true, `Signed URL creation failed: ${JSON.stringify(signedPayload)}`);
const signedPath = signedPayload.signedURL;
const signedUrl = signedPath.startsWith('http') ? signedPath : `${baseUrl}/storage/v1${signedPath.startsWith('/') ? signedPath : `/${signedPath}`}`;

// Registry revocation blocks new Storage API requests but cannot invalidate an issued bearer URL.
await rpc(a1.access_token, 'revoke_my_current_device_session', { p_device_key: installationKey });
const deniedUpload = await fetch(`${baseUrl}/storage/v1/object/pearl-message-media/${conversationId}/${accountA.session.user.id}/after-revocation.txt`, {
  method: 'POST',
  headers: { ...headers(a1.access_token), 'content-type': 'text/plain' },
  body: 'must be denied',
});
assert.equal(deniedUpload.ok, false, 'Fresh Storage upload is denied after registry revocation.');
const oldSignedRead = await fetch(signedUrl, { headers: { apikey: anonKey } });
assert.equal(oldSignedRead.ok, true, 'Previously issued signed URL remains usable until its own expiry.');

console.log('PASS: registration required; two sessions on one installation; revoke with stale JWT; refresh after registry revocation; fresh sign-in; stale JWT after sign-out; account separation; active-member message read; revoked-member message denial; Storage denial and signed-URL limitation.');
