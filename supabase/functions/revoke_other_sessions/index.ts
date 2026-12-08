// Supabase Edge Function: revoke_other_sessions
// Module 8 - Phase 3: Server-side session revocation for Single-Active-Device
// enforcement and "Log out of all other devices".
//
// Uses SUPABASE_SERVICE_ROLE_KEY (stored strictly in Supabase Secrets) to call
// Supabase Auth Admin API `signOut(jwt, 'others')` so other devices' JWT refresh
// tokens are immediately invalidated server-side.

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.49.1';

Deno.serve(async (req: Request) => {
  if (req.method !== 'POST') {
    return new Response(JSON.stringify({ error: 'Method not allowed' }), {
      status: 405,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const supabaseUrl = Deno.env.get('SUPABASE_URL');
  const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  const anonKey = Deno.env.get('SUPABASE_ANON_KEY');

  if (!supabaseUrl || !serviceRoleKey || !anonKey) {
    return new Response(JSON.stringify({ error: 'Missing Supabase env config' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const authHeader = req.headers.get('Authorization') ?? '';
  const jwt = authHeader.replace(/^Bearer\s+/i, '').trim();
  if (!jwt) {
    return new Response(JSON.stringify({ error: 'Unauthorized' }), {
      status: 401,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  // Verify caller's JWT first
  const userClient = createClient(supabaseUrl, anonKey, {
    global: { headers: { Authorization: `Bearer ${jwt}` } },
    auth: { persistSession: false },
  });
  const { data: userData, error: userErr } = await userClient.auth.getUser(jwt);
  if (userErr || !userData?.user) {
    return new Response(JSON.stringify({ error: 'Unauthorized' }), {
      status: 401,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const adminClient = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false },
  });

  // Revoke ALL other refresh sessions for this user while keeping current device signed in
  const { error: signOutErr } = await adminClient.auth.admin.signOut(jwt, 'others');
  if (signOutErr) {
    return new Response(
      JSON.stringify({ ok: false, error: 'Could not revoke other auth sessions' }),
      { status: 500, headers: { 'Content-Type': 'application/json' } },
    );
  }

  return new Response(
    JSON.stringify({ ok: true, scope: 'others', user_id: userData.user.id }),
    { status: 200, headers: { 'Content-Type': 'application/json' } },
  );
});

