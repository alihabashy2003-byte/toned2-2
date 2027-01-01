-- Run after team.sql. Only n8n (service role) can call these.
create or replace function g_monthly() returns json language sql security definer set search_path=public as $$
with d as (select (now() at time zone 'Africa/Cairo')::date t),
m as (select g.slug, a.id, a.name, a.phone, x.ends,
  coalesce(sum(p.amount) filter (where p.at>now()-interval '30 days'),0) paid,
  count(p.id) filter (where p.at>now()-interval '30 days') n_new,
  count(p.id) filter (where p.at<=now()-interval '30 days') n_old
 from gyms g join t_app a on a.coach_id=g.owner join memberships x on x.client_id=a.id
 left join payments p on p.client_id=a.id and p.gym=g.slug group by g.slug,a.id,x.ends),
r as (select m.*, case when ends<d.t and ends>=d.t-30 then 'Left' when ends<d.t then 'Old' when n_new>0 and n_old>0 then 'Renewed' when n_new>0 then 'New' else 'Active' end status from m,d)
select coalesce(json_agg(z),'[]') from (select g.name gym, g.slug, g.color, u.email,
 (select coalesce(sum(amount),0) from payments p where p.gym=g.slug and p.at>now()-interval '30 days') sales,
 count(*) filter (where r.status='Renewed') renewed, count(*) filter (where r.status='New') joined,
 count(*) filter (where r.status='Left') left_count, count(*) filter (where r.status in('Active','Renewed','New')) active,
 round(100.0*count(*) filter (where r.status in('Active','Renewed'))/nullif(count(*) filter (where r.status in('Active','Renewed','Left')),0)) retention,
 coalesce(json_agg(json_build_object('Member',r.name,'Phone',r.phone,'Status',r.status,'Ends',r.ends,'Paid last 30 days',r.paid)) filter (where r.status<>'Old'),'[]') members
 from gyms g join auth.users u on u.id=g.owner join r on r.slug=g.slug group by g.slug,u.email) z $$;

create table if not exists nudges(client_id uuid primary key references t_app(id) on delete cascade, at timestamptz not null);
alter table nudges enable row level security; revoke all on nudges from anon,authenticated;
-- active members with a phone, no visit for 3+ days, one message per absence
create or replace function g_inactive() returns table(phone text,name text,gym text) language sql security definer set search_path=public as $$
with due as (select a.id, regexp_replace(a.phone,'\D','','g') ph, a.name, g.name gym from t_app a join gyms g on g.owner=a.coach_id
 join memberships m on m.client_id=a.id and m.ends>=current_date
 join lateral (select max(at) last from checkins k where k.client_id=a.id) v on v.last<now()-interval '3 days'
 left join nudges n on n.client_id=a.id where a.phone<>'' and (n.at is null or n.at<v.last)),
mark as (insert into nudges select id,now() from due on conflict(client_id) do update set at=now())
select case when ph like '0%' then '2'||ph else ph end, name::text, gym from due $$;
revoke execute on function g_monthly(), g_inactive() from public,anon,authenticated;
grant execute on function g_monthly(), g_inactive() to service_role;
notify pgrst,'reload schema';
