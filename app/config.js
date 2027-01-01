// Which database this website uses, so nobody needs a setup link to connect.
// Both values are safe to publish: logins and row-level security protect the data.
// NEVER put a secret or service_role key here.
//
// They count only at the web address in SITE. Another team's copy of this app, at its own address,
// ignores them. To use this for your own copy, change SITE, url and key to yours.
// A setup link for a different database still wins on the device that opened it.
(function () {
  const SITE = 'https://jasong8924.github.io/frc-scouting/';
  const url = 'https://uecgrjtpfbwubmmpmsbl.supabase.co';
  const key = 'sb_publishable_r5sPRRqzi77Hf4PcdLLMBQ_AiZ3pcvB';
  // Moving to a new database: change url and key above, and add the old url here.
  // Devices that remember the old one then switch by themselves.
  const OLD = [];

  if (!location.href.toLowerCase().startsWith(SITE.toLowerCase())) return;
  // true: the 2027 stats, charts, match results, events and teams open without a login. It needs the public views in
  // sql/test-2027-public.sql, which leave out scout names and comments. false: every page needs a login.
  const publicStats = true;
  window.SCOUT_CONFIG = { url: url, key: key, publicStats: publicStats };
  try {
    const c = JSON.parse(localStorage.getItem('cfg'));
    if (c && c.url && (c.url === url && c.key !== key || OLD.includes(c.url))) {
      delete c.url; delete c.key; localStorage.setItem('cfg', JSON.stringify(c));
    }
  } catch (e) {}
})();
