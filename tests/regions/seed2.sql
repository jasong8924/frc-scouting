insert into public.regions values ('CHS','Chesapeake',true);
update public.teams set district='CHS' where team_number in (122,339);
update public.events set region='CHS' where event_key='2027VAPOR'; update public.events set region=null where event_key='2027CMPTX';
insert into public.region_admins(user_id,region) select id, case when email like 'ra_chs%' then 'CHS' else 'FMA' end from auth.users where email in ('ra_fma@x.org','ra_fma2@x.org','ra_chs@x.org','ra_no2fa@x.org','disabled_ra@x.org');
insert into public.disabled_logins(user_id,disabled_by) select a.id,b.id from (values ('disabled_ra','primary'),('disabled_by_primary','primary'),('disabled_by_ra','ra_fma2')) v(x,y) join auth.users a on a.email=x||'@x.org' join auth.users b on b.email=y||'@x.org';
