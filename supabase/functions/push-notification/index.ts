// Supabase Database Webhook target for INSERTs into public.notifications.
// Sends generic, content-free FCM notifications. Never forwards message text.
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { importPKCS8, SignJWT } from 'npm:jose@5.9.6';

const corsHeaders = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-pearl-webhook-secret' };
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { ...corsHeaders, 'Content-Type': 'application/json' } });

async function googleAccessToken(serviceAccount: { client_email: string; private_key: string; token_uri?: string }) {
  const now = Math.floor(Date.now() / 1000);
  const key = await importPKCS8(serviceAccount.private_key, 'RS256');
  const assertion = await new SignJWT({ scope: 'https://www.googleapis.com/auth/firebase.messaging' })
    .setProtectedHeader({ alg: 'RS256', typ: 'JWT' })
    .setIssuer(serviceAccount.client_email).setSubject(serviceAccount.client_email)
    .setAudience(serviceAccount.token_uri ?? 'https://oauth2.googleapis.com/token')
    .setIssuedAt(now).setExpirationTime(now + 3500).sign(key);
  const response = await fetch(serviceAccount.token_uri ?? 'https://oauth2.googleapis.com/token', {
    method: 'POST', headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion }),
  });
  if (!response.ok) throw new Error(`Google OAuth failed (${response.status})`);
  const payload = await response.json();
  return payload.access_token as string;
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return json({ error: 'Method not allowed' }, 405);
  const webhookSecret = Deno.env.get('PEARL_PUSH_WEBHOOK_SECRET');
  if (!webhookSecret || req.headers.get('x-pearl-webhook-secret') !== webhookSecret) return json({ error: 'Unauthorized' }, 401);
  try {
    const event = await req.json();
    const row = event?.record;
    if (event?.type !== 'INSERT' || event?.table !== 'notifications' || !row?.id || !row?.user_id) return json({ ignored: true });
    const supabaseUrl = Deno.env.get('SUPABASE_URL')!;
    const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
    const projectId = Deno.env.get('FIREBASE_PROJECT_ID')!;
    const accountRaw = Deno.env.get('FIREBASE_SERVICE_ACCOUNT_JSON')!;
    if (!supabaseUrl || !serviceKey || !projectId || !accountRaw) throw new Error('Push service configuration is incomplete');
    const account = JSON.parse(accountRaw);
    const admin = createClient(supabaseUrl, serviceKey, { auth: { persistSession: false } });
    // Service-role requests bypass RLS, so dispatch must use the explicit
    // session-aware database function rather than reading the token table.
    const { data: devices, error } = await admin.rpc('list_active_push_tokens', {
      target_user_id: row.user_id,
    });
    if (error) throw error;
    if (!devices?.length) return json({ sent: 0 });
    const accessToken = await googleAccessToken(account);
    let sent = 0;
    for (const device of devices) {
      const result = await fetch(`https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`, {
        method: 'POST', headers: { authorization: `Bearer ${accessToken}`, 'content-type': 'application/json' },
        body: JSON.stringify({ message: {
          token: device.token,
          notification: { title: 'Pearl Unity', body: row.notification_type === 'group_message' ? 'New group activity' : 'You have a new message' },
          data: { notification_id: String(row.id), conversation_id: String(row.conversation_id ?? ''), type: String(row.notification_type ?? 'message') },
          android: { priority: 'HIGH', notification: { channel_id: 'pearl_messages', sound: 'default' } },
          apns: { payload: { aps: { sound: 'default', 'content-available': 1 } } },
        } }),
      });
      if (result.ok) { sent++; continue; }
      const failure = await result.text();
      // Disable only definitively invalid/unregistered tokens. Transient errors are retained.
      if (failure.includes('UNREGISTERED')) {
        await admin.from('device_push_tokens').update({ disabled_at: new Date().toISOString() }).eq('id', device.id);
      }
    }
    return json({ sent, attempted: devices.length });
  } catch (error) {
    console.error('Push dispatch failed', error instanceof Error ? error.message : 'unknown error');
    return json({ error: 'Push dispatch failed' }, 500);
  }
});
