create schema tst;
create table tst.t(n serial, grp text, who text, what text, q text, want text);
create function tst.try(p_who text, p_q text) returns text language plpgsql as $$
declare u uuid; aal text := case when p_who in ('ra_no2fa','primary_no2fa') then 'aal1' else 'aal2' end; r int; msg text;
begin
  select id into u from auth.users where email = p_who||'@x.org';
  if p_who <> 'anon' and u is null then raise exception 'no such test user %', p_who; end if;
  p_q := replace(p_q,'@me',coalesce(u::text,''));
  begin
    perform set_config('request.jwt.claims', case when p_who='anon' then '' else json_build_object('sub',u,'email',p_who||'@x.org','aal',aal)::text end, true);
    perform set_config('role', case when p_who='anon' then 'anon' else 'authenticated' end, true);
    execute p_q; get diagnostics r = row_count;
    raise exception using errcode='ZZ001', message = r::text;
  exception when sqlstate 'ZZ001' then msg := case when sqlerrm='0' then 'n: no rows' else 'y: '||sqlerrm||' row(s)' end;
            when others then msg := 'n: '||sqlerrm; end;
  return msg;
end $$;
