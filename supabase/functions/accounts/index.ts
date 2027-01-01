// Makes logins for the scouting app, so nobody needs the Supabase dashboard for it.
//   signup        anyone: ask for a login (no role, so no access, until an admin approves it)
//   create        admin: make a login that works right away
//   set_password  admin: give a login a new password
//   decline       admin: turn down a sign-up and delete its login
//   reset_2fa     admin (signed in with a 2FA code): remove a login's authenticator apps, for a lost phone
//   disable       admin: block a login (its email can't sign in or sign up again); enable undoes it
//   email_signup  admin: email someone the sign-up link
//   delete        admin: delete a login for good (its scans stay; the email can sign up again)
// Deploy with "Verify JWT" OFF: people signing up have no login yet. Every admin action below is
// checked by the database using the caller's own sign-in.
// Email (optional): set these under Edge Functions > Secrets. Without them everything else still works.
//   SMTP_HOST, SMTP_PORT (not 25 or 587, which Supabase blocks), SMTP_USER, SMTP_PASS
//   SMTP_FROM     the sender's address, if it isn't SMTP_USER       SMTP_NAME   the sender's name
//   ADMIN_EMAIL   gets an email when someone signs up, and the replies to emails the app sends
//   APP_URL       the app's address, ending in /app/, for the link in that email
import { createClient } from 'npm:@supabase/supabase-js@2.120.0';
import nodemailer from 'npm:nodemailer@6.9.16';

declare const EdgeRuntime: { waitUntil(p: Promise<unknown>): void };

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

// ---- Email ----
const env = (k: string) => (Deno.env.get(k) || '').trim();
const canMail = () => !!(env('SMTP_HOST') && env('SMTP_PORT') && env('SMTP_USER') && env('SMTP_PASS'));
async function sendMail(m: { to: string; replyTo?: string; subject: string; text: string; html: string }) {
  const port = Number(env('SMTP_PORT'));
  const t = nodemailer.createTransport({ host: env('SMTP_HOST'), port, secure: port === 465, requireTLS: port !== 465,     // always encrypted
    auth: { user: env('SMTP_USER'), pass: Deno.env.get('SMTP_PASS') }, connectionTimeout: 10000, greetingTimeout: 10000, socketTimeout: 20000 });
  try {
    await t.sendMail({ from: { name: env('SMTP_NAME') || 'WatchDawg Scouting App', address: env('SMTP_FROM') || env('SMTP_USER') }, ...m, replyTo: m.replyTo || env('ADMIN_EMAIL') || undefined });
  } finally { t.close(); }
}
const x = (t: unknown) => String(t ?? '').replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]!));
const FONT = 'font-family:Arial,Helvetica,sans-serif;';
const row = (html: string, pad: string, style = 'font-size:16px;line-height:1.5;color:#2b1519;') =>
  '<tr><td bgcolor="#fffaf2" style="background:#fffaf2;padding:' + pad + ';"><p style="margin:0;' + FONT + style + '">' + html + '</p></td></tr>';
const middle = (html: string) => '<table role="presentation" align="center" cellpadding="0" cellspacing="0" border="0" style="margin:0 auto;"><tr><td>' + html + '</td></tr></table>';
const card = (rows: string) => '<table role="presentation" width="520" cellpadding="0" cellspacing="0" border="0" style="width:520px;max-width:100%;background:#fffaf2;border:1px solid #dccdbf;border-collapse:collapse;">' + rows + '</table>';

// The sign-up invitation. The words are fixed here: the page sends only the address and the link
function invitation(link: URL, us: { team: number | null; name: string | null }) {
  const ours = us.team === 1712, l = link.href, icons = x(new URL('icons/', link).href), brand = ((us.name ? us.name + ' ' : '') + 'Scouting');       // the header picture names Dawgma
  const which = ours ? 'the WatchDawg Scouting App, made by Dawgma, FRC Team 1712' : (us.team ? 'the ' + ['Team ' + us.team, us.name].filter(Boolean).join(' ') : 'our') + ' scouting app';
  const how = 'Fill in your team number, name, email and a password. The person signing up needs to be an adult mentor or coach for the team. Once we approve the request, you can sign in.';
  const sign = ours ? 'Dawgma, FRC Team 1712' : 'The ' + brand + ' Team';
  return {
    subject: 'Sign up for ' + (ours ? 'the WatchDawg Scouting App' : which),
    text: ['Come scout with us!', 'Here is the link to sign up for ' + which + ':', l, how, 'Thank You,\n' + sign].join('\n\n'),
    html: card((ours ? '<tr><td bgcolor="#7a1f2e" style="background:#7a1f2e;padding:0;"><img src="' + icons + 'email-header.png" width="520" height="206" alt="WatchDawg Scouting App, made by Dawgma, FRC Team 1712" border="0" style="display:block;border:0;width:100%;max-width:520px;height:auto;"></td></tr>'
        : '<tr><td bgcolor="#7a1f2e" style="background:#7a1f2e;padding:24px;">' + middle('<img src="' + icons + 'icon-192.png" width="96" height="96" alt="" border="0">') + '</td></tr>' +
          row('<b>' + x(brand) + '</b>' + (us.team ? ', FRC Team ' + us.team : ''), '20px 28px 0')) +
      row('<b>Come scout with us!</b>', '28px 28px 0', 'font-size:20px;color:#2b1519;') +
      row('Here is the link to sign up for ' + x(which) + '.', '16px 28px 0') + row(how, '16px 28px 0') +
      '<tr><td bgcolor="#fffaf2" style="background:#fffaf2;padding:24px 28px 0;">' + middle('<a href="' + x(l) + '"><img src="' + icons + 'email-signup.png" width="130" height="46" alt="Sign Up" border="0" style="display:block;border:0;"></a>') + '</td></tr>' +
      row('Thank You,<br><b>' + x(sign) + '</b>', '24px 28px 28px') +
      '<tr><td bgcolor="#fffaf2" style="background:#fffaf2;padding:16px 28px;border-top:1px solid #dccdbf;"><p style="margin:0;' + FONT + 'font-size:12px;line-height:1.5;color:#7a5a5f;">Button not working? Copy this link into your browser:<br>' +
        '<a href="' + x(l) + '" style="color:#7a1f2e;">' + x(l) + '</a></p></td></tr>'),
  };
}
// Tells the admins that someone is waiting. Strangers fill in that form, so what they typed is shown as plain text only
function waitingNotice(s: { person: string; email: string; team: number; note: string }, info: { name?: string; waiting?: number }) {
  const team = 'Team ' + s.team + (info.name ? ' ' + info.name : ''), page = /^https:\/\/.+\/$/.test(env('APP_URL')) ? env('APP_URL') + 'users.html' : '';
  const facts = [['Team', team], ['Name', s.person], ['Email', s.email], ...(s.note ? [['Note', s.note]] : [])];
  const count = info.waiting === 1 ? '1 sign-up is waiting for approval.' : (info.waiting || 'Some') + ' sign-ups are waiting for approval.';
  return {
    subject: 'New sign-up: ' + team,
    text: ['Someone asked for a login to the scouting app.', facts.map(([k, v]) => k + ': ' + v).join('\n'), count, page ? 'Approve or decline it on User Admin:\n' + page : 'Approve or decline it on the User Admin page.'].join('\n\n'),
    html: card(row('<b>Someone asked for a login</b>', '24px 28px 0', 'font-size:20px;color:#7a1f2e;') + row(facts.map(([k, v]) => '<b>' + k + ':</b> ' + x(v)).join('<br>'), '16px 28px 0') +
      row(count + ' ' + (page ? '<a href="' + x(page) + '" style="color:#7a1f2e;"><b>Open User Admin</b></a>' : 'Open User Admin') + ' to approve or decline it.', '16px 28px 24px')),
  };
}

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
      if (canMail() && env('ADMIN_EMAIL')) {                              // after the answer goes back: a slow mail server never holds up a sign-up
        const who = email(b.email), note = text(b.note, 300);
        EdgeRuntime.waitUntil((async () => {
          const { data } = await root.rpc('signup_notice', { p_team: team });
          await sendMail({ to: env('ADMIN_EMAIL'), replyTo: who, ...waitingNotice({ person, email: who, team, note }, data || {}) });
        })().catch((e) => console.error('Sign-up notice not sent:', e)));
      }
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
    if (b.action === 'email_signup') {
      if (!canMail()) throw new Refused("Email isn't set up yet.");
      const to = email(b.email);
      let link: URL; try { link = new URL(text(b.link, 2000)); } catch { throw new Refused("That sign-up link isn't valid."); }
      if (link.protocol !== 'https:' || !link.pathname.endsWith('/index.html') || link.searchParams.get('signup') !== '1') throw new Refused("That sign-up link isn't valid.");
      const { data: us, error } = await me.rpc('log_app_email', { p_to: to, p_kind: 'sign-up link' });      // checks the limits and records who sent it
      if (error) throw new Refused(error.message);
      try { await sendMail({ to, ...invitation(link, us) }); }
      catch (e) { console.error(e); throw new Refused("The mail server didn't send it. Try again, or use Copy Link."); }
      return reply({ ok: true, message: 'Sign-up link emailed to ' + to + ". If it doesn't arrive, have them check their junk folder." });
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
