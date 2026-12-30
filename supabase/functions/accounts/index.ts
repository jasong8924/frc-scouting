// Makes logins for the scouting app, so nobody needs the Supabase dashboard for it.
//   signup        anyone: ask for a login (no role, so no access, until an admin approves it)
//   create        admin: make a login that works right away
//   set_password  admin: give a login a new password
//   decline       admin: turn down a sign-up and delete its login
//   reset_2fa     admin (signed in with a 2FA code): remove a login's authenticator apps, for a lost phone
//   disable       admin: block a login (its email can't sign in or sign up again); enable undoes it
//   delete        admin: delete a login for good (its scans stay; the email can sign up again)
// Deploy with "Verify JWT" OFF: people signing up have no login yet. Every admin action below is
// checked by the database using the caller's own sign-in.
import { createClient } from 'npm:@supabase/supabase-js@2.120.0';

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const reply = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...CORS, 'Content-Type': 'application/json' } });
class Refused extends Error {}
const text = (v: unknown, max: number) => (typeof v === 'string' ? v.trim().slice(0, max) : '');

const URL_ = Deno.env.get('SUPABASE_URL')!;
const SECRET = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ||
  JSON.parse(Deno.env.get('SUPABASE_SECRET_KEYS') || '{}').default;
const OPTS = { auth: { persistSession: false, autoRefreshToken: false } };

// What the sign-up checkbox says (app/index.html, id="suAgree"). The two must match exactly; the wording
// is saved with each sign-up, so there is a record of what the person confirmed and when.
const AGREEMENT = 'I confirm that I am a mentor or coach for this team, that I am at least 18 years old, and that I am authorized to request this login for the team.';

function email(v: unknown) {
  const e = text(v, 200).toLowerCase();
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(e)) throw new Refused('Enter a full email address.');
  return e;
}
function password(v: unknown) {
  const p = typeof v === 'string' ? v : '';
  if (p.length < 8) throw new Refused('The password needs at least 8 characters.');
  if (new TextEncoder().encode(p).length > 72) throw new Refused('That password is too long (72 characters at most).');
  return p;
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  if (req.method !== 'POST') return reply({ error: 'POST only' }, 405);
  try {
    const b = await req.json().catch(() => ({})) || {};
    const root = createClient(URL_, SECRET, OPTS);                      // full access: use with care
    const newLogin = async () => {
      const { data, error } = await root.auth.admin.createUser({
        email: email(b.email), password: password(b.password), email_confirm: true });
      if (error) {
        throw new Refused(error.code === 'email_exists' || /already/i.test(error.message)
          ? 'There is already a login with that email.' : error.message);
      }
      return data.user!.id;
    };

    if (b.action === 'signup') {
      if (b.website) return reply({ ok: true });                         // hidden box: only bots fill it in
      const person = text(b.person, 80), team = Number(b.team_number);
      if (!person) throw new Refused('Enter your name.');
      if (!Number.isInteger(team) || team < 1 || team > 99999) throw new Refused('Enter your team number.');
      email(b.email); password(b.password);
      if (b.agreed !== AGREEMENT) throw new Refused('Check the box to confirm you are an adult mentor or coach for this team. If it is checked, reload the page and try again.');
      const { data: closed, error } = await root.rpc('signup_open');
      if (error) throw error;
      if (closed) throw new Refused(closed);
      const id = await newLogin();
      const saved = await root.rpc('record_signup', { p_user: id, p_person: person, p_team: team, p_note: text(b.note, 300), p_agreed: AGREEMENT });
      if (saved.error) { await root.auth.admin.deleteUser(id); throw new Refused(saved.error.message); }
      return reply({ ok: true });
    }

    // Everything else is for admins. "me" acts as the caller, so the database checks and records who it is.
    const auth = req.headers.get('Authorization') || '', apikey = req.headers.get('apikey') || '';
    if (!auth || !apikey) return reply({ error: 'Sign in first.' }, 401);
    const me = createClient(URL_, apikey, { ...OPTS, global: { headers: { Authorization: auth } } });
    const { data: admin } = await me.rpc('has_role', { r: 'admin' });
    if (admin !== true) return reply({ error: 'Only admins can do this.' }, 403);

    if (b.action === 'create') {
      const id = await newLogin();
      const done = await me.rpc('approve_login', { p_user: id, p_role: b.role, p_event: b.event || null, p_name: text(b.name, 80) || null });
      if (done.error) { await root.auth.admin.deleteUser(id); throw new Refused(done.error.message); }
      return reply({ ok: true, message: done.data });
    }
    if (b.action === 'set_password') {
      const p = password(b.password), who = email(b.email);
      const { data: id, error } = await me.rpc('password_reset_user', { p_email: who });
      if (error) throw new Refused(error.message);
      const r = await root.auth.admin.updateUserById(id, { password: p });
      if (r.error) throw new Refused(r.error.message);
      return reply({ ok: true, message: 'New password set for ' + who });
    }
    if (b.action === 'reset_2fa') {
      const who = email(b.email);
      const { data: id, error } = await me.rpc('two_factor_reset_user', { p_email: who });      // checks and records who asked
      if (error) throw new Refused(error.message);
      const list = await root.auth.admin.mfa.listFactors({ userId: id });
      if (list.error) throw new Refused(list.error.message);
      for (const f of list.data.factors) {
        const r = await root.auth.admin.mfa.deleteFactor({ id: f.id, userId: id });
        if (r.error) throw new Refused("2FA wasn't fully reset for " + who + '. Try again. (' + r.error.message + ')');
      }
      return reply({ ok: true, message: '2FA reset for ' + who + '. They have to set it up again at their next sign-in: ask them to do it right away.' });
    }
    if (b.action === 'decline') {
      const { error } = await me.rpc('decline_signup', { p_user: b.user_id });
      if (error) throw new Refused(error.message);
      const r = await root.auth.admin.deleteUser(b.user_id);
      if (r.error) throw new Refused("Declined, but the login couldn't be deleted: " + r.error.message);
      return reply({ ok: true, message: 'Sign-up declined and its login deleted' });
    }
    if (b.action === 'disable' || b.action === 'enable') {
      const off = b.action === 'disable', who = email(b.email);
      const { data: id, error } = await me.rpc('set_login_disabled', { p_email: who, p_disabled: off });
      if (error) throw new Refused(error.message);
      const r = await root.auth.admin.updateUserById(id, { ban_duration: off ? '876000h' : 'none' });    // 100 years
      if (r.error) {
        if (off) throw new Refused(who + " can't see any data now, but its sign-in couldn't be blocked. Tap Disable again. (" + r.error.message + ')');
        await me.rpc('set_login_disabled', { p_email: who, p_disabled: true });                            // leave it as it was
        throw new Refused("Couldn't enable " + who + ': ' + r.error.message);
      }
      return reply({ ok: true, message: who + (off ? ' is disabled' : ' is enabled again, with the roles it had') });
    }
    if (b.action === 'delete') {
      const who = email(b.email);
      const { data: id, error } = await me.rpc('delete_login_user', { p_email: who });           // checks and records who asked
      if (error) throw new Refused(error.message);
      if (!id) throw new Refused("Couldn't find the login for " + who + '.');
      const r = await root.auth.admin.deleteUser(id);
      if (r.error) throw new Refused(who + " wasn't deleted. Try again. (" + r.error.message + ')');
      return reply({ ok: true, message: who + ' is deleted' });
    }
    return reply({ error: 'Unknown action' }, 400);
  } catch (e) {
    if (e instanceof Refused) return reply({ error: e.message }, 400);
    console.error(e);
    return reply({ error: 'Something went wrong. Please try again.' }, 500);
  }
});
