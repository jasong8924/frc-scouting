-- ---------- Email the app sends itself (User Admin page) ----------
-- The "accounts" Edge Function sends these through the team's own mail server. This checks that an admin is asking, holds
-- the limits, and records each one in the audit log before it goes out. Safe to re-run.
create or replace function public.log_app_email(p_to text, p_kind text)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare e text := lower(btrim(coalesce(p_to, '')));
begin
  if auth.uid() is null or not public.has_role('admin') then raise exception 'Only admins can send email from the app' using errcode = '42501'; end if;
  if e !~ '^[^\s@<>",;]+@[^\s@<>",;]+\.[^\s@<>",;]+$' or length(e) > 200 then raise exception 'Enter one full email address.'; end if;
  perform pg_advisory_xact_lock(1712002);          -- one at a time, so the limits hold
  if (select count(*) from public.audit_log where table_name = 'emails' and at > now() - interval '1 hour') >= 40 then
    raise exception 'The app has sent 40 emails in the last hour, which is its limit. Try again later.';
  end if;
  if (select count(*) from public.audit_log where table_name = 'emails' and at > now() - interval '1 hour' and new_data ->> 'to' = e) >= 3 then
    raise exception '% has been sent 3 emails in the last hour. Ask them to check their junk folder.', e;
  end if;
  insert into public.audit_log (user_id, user_email, table_name, action, new_data)
  values (auth.uid(), auth.jwt() ->> 'email', 'emails', 'SEND', jsonb_build_object('to', e, 'kind', left(p_kind, 40)));
  return (select jsonb_build_object('team', s.team_number, 'name', coalesce(t.nickname, s.team_name))
            from public.team_settings s left join public.teams t on t.team_number = s.team_number where s.id = 1);
end $$;

-- For the "someone signed up" email to the admins. Used by the Edge Function only
create or replace function public.signup_notice(p_team int)
returns jsonb language sql stable security definer set search_path = ''
as $$
  select jsonb_build_object('name', (select nickname from public.teams where team_number = p_team),
                            'waiting', (select count(*) from public.signups where status = 'pending'));
$$;
revoke all on function public.log_app_email(text, text), public.signup_notice(int) from public, anon, authenticated;
grant execute on function public.log_app_email(text, text) to authenticated;
grant execute on function public.signup_notice(int) to service_role;
