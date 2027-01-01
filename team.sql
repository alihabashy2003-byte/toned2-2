-- Run LAST in Supabase SQL Editor (after phone.sql)
alter table gyms add column if not exists instapay text default '';
create table if not exists gym_staff(gym text references gyms(slug) on delete cascade, user_id uuid references t_app(id) on delete cascade, role text check(role in('reception','trainer')), primary key(gym,user_id));
create table if not exists g_pass_t(client_id uuid primary key references t_app(id) on delete cascade, token uuid unique, expires timestamptz);
create table if not exists checkins(id bigserial primary key, gym text, client_id uuid references t_app(id) on delete cascade, at timestamptz default now(), ok boolean);
create table if not exists classes(id uuid primary key default gen_random_uuid(), gym text references gyms(slug) on delete cascade, title text, starts timestamptz, seats int check(seats>0));
create table if not exists bookings(class_id uuid references classes(id) on delete cascade, client_id uuid references t_app(id) on delete cascade, at timestamptz default now(), primary key(class_id,client_id));
create table if not exists payments(id bigserial primary key, gym text, client_id uuid references t_app(id) on delete set null, amount numeric check(amount>=0), method text, days int, by_user uuid, at timestamptz default now());
do $$ declare t text; begin foreach t in array array['gym_staff','g_pass_t','checkins','classes','bookings','payments'] loop
 execute format('alter table %I enable row level security',t); execute format('revoke all on %I from anon,authenticated',t); end loop; end $$;

create or replace function g_me() returns json language sql security definer set search_path=public as $$
 select json_build_object('slug',g.slug,'name',g.name,'logo',g.logo,'color',g.color,'instapay',g.instapay,'code',a.code,
  'role',case when g.owner=a.id then 'owner' else coalesce(s.role,case when g.slug is not null then 'member' end) end)
 from t_app a left join gym_staff s on s.user_id=a.id
 left join lateral (select * from gyms x where x.owner=a.id or x.slug=s.gym or x.owner=a.coach_id order by (x.owner=a.id) desc, (x.slug=s.gym) desc nulls last limit 1) g on true
 where a.id=auth.uid() limit 1 $$;
create or replace function g_need(roles text[]) returns text language plpgsql security definer set search_path=public as $$
declare m json:=g_me(); begin if not coalesce(m->>'role'=any(roles),false) then raise exception 'Not allowed'; end if; return m->>'slug'; end $$;

create or replace function g_qr() returns uuid language sql security definer set search_path=public as $$
 insert into g_pass_t values(auth.uid(),gen_random_uuid(),now()+interval '60 seconds')
 on conflict(client_id) do update set token=excluded.token, expires=excluded.expires returning token $$;
create or replace function g_scan(t uuid) returns json language plpgsql security definer set search_path=public as $$
declare s text:=g_need(array['owner','reception']); c uuid; n text; e date; today date:=(now() at time zone 'Africa/Cairo')::date; begin
 delete from g_pass_t p using t_app a, gyms g where p.token=t and p.expires>now() and a.id=p.client_id and g.slug=s and a.coach_id=g.owner returning a.id,a.name into c,n;
 if c is null then return null; end if;
 select ends into e from memberships where client_id=c;
 insert into checkins(gym,client_id,ok) values(s,c,coalesce(e>=today,false));
 return json_build_object('name',n,'ends',e,'left',e-today); end $$;

create or replace function g_members() returns table(id uuid,name text,phone text,ends date,days int) language plpgsql security definer set search_path=public as $$
declare s text:=g_need(array['owner','reception']); begin
 return query select a.id,a.name::text,a.phone::text,m.ends,m.ends-(now() at time zone 'Africa/Cairo')::date from t_app a join gyms g on g.slug=s and a.coach_id=g.owner left join memberships m on m.client_id=a.id order by m.ends nulls first; end $$;
create or replace function g_renew(c uuid, d int, amt numeric, how text) returns void language plpgsql security definer set search_path=public as $$
declare s text:=g_need(array['owner','reception']); today date:=(now() at time zone 'Africa/Cairo')::date; begin
 if d not between 1 and 730 or not exists(select 1 from t_app a join gyms g on g.slug=s and a.coach_id=g.owner where a.id=c) then raise exception 'Invalid'; end if;
 insert into memberships(client_id,starts,ends) values(c,today,today+d)
 on conflict(client_id) do update set ends=greatest(memberships.ends,today)+d, reminded=null;
 insert into payments(gym,client_id,amount,method,days,by_user) values(s,c,amt,how,d,auth.uid()); end $$;

create or replace function g_staff_set(c text, r text) returns void language plpgsql security definer set search_path=public as $$
declare s text:=g_need(array['owner']); u uuid; begin
 select id into u from t_app where code=lower(trim(c)) and id<>auth.uid(); if u is null then raise exception 'Code not found'; end if;
 delete from gym_staff where gym=s and user_id=u;
 if r in('reception','trainer') then insert into gym_staff values(s,u,r); end if; end $$;
create or replace function g_pay_set(v text) returns void language plpgsql security definer set search_path=public as $$
declare s text:=g_need(array['owner']); begin update gyms set instapay=left(v,60) where slug=s; end $$;

create or replace function g_classes() returns table(id uuid,title text,starts timestamptz,seats int,taken int,pos int) language plpgsql security definer set search_path=public as $$
declare s text:=g_need(array['owner','reception','trainer','member']); begin
 return query select c.id,c.title,c.starts,c.seats,(select count(*)::int from bookings b where b.class_id=c.id),
 (select (select count(*)::int from bookings o where o.class_id=c.id and o.at<=b.at) from bookings b where b.class_id=c.id and b.client_id=auth.uid())
 from classes c where c.gym=s and c.starts>now() order by c.starts; end $$;
create or replace function g_class_add(t text, w timestamptz, n int) returns void language plpgsql security definer set search_path=public as $$
declare s text:=g_need(array['owner','trainer']); begin insert into classes(gym,title,starts,seats) values(s,left(t,60),w,n); end $$;
create or replace function g_book(c uuid, yes boolean) returns void language plpgsql security definer set search_path=public as $$
declare s text:=g_need(array['member']); begin
 if not exists(select 1 from classes where id=c and gym=s and starts>now()) then raise exception 'Class closed'; end if;
 if yes then insert into bookings(class_id,client_id) values(c,auth.uid()) on conflict do nothing;
 else delete from bookings where class_id=c and client_id=auth.uid(); end if; end $$;

create or replace function g_report() returns json language plpgsql security definer set search_path=public as $$
declare s text:=g_need(array['owner']); o uuid; today date:=(now() at time zone 'Africa/Cairo')::date; begin
 select owner into o from gyms where slug=s;
 return json_build_object(
 'active',(select count(*) from memberships m join t_app a on a.id=m.client_id where a.coach_id=o and m.ends>=today),
 'expiring',(select count(*) from memberships m join t_app a on a.id=m.client_id where a.coach_id=o and m.ends between today and today+7),
 'today',(select count(distinct client_id) from checkins where gym=s and ok and (at at time zone 'Africa/Cairo')::date=today),
 'month',(select coalesce(sum(amount),0) from payments where gym=s and date_trunc('month',at at time zone 'Africa/Cairo')=date_trunc('month',today::timestamp)),
 'hour',(select extract(hour from at at time zone 'Africa/Cairo') from checkins where gym=s group by 1 order by count(*) desc limit 1),
 'absent',(select coalesce(json_agg(a.name),'[]') from t_app a join memberships m on m.client_id=a.id where a.coach_id=o and m.ends>=today and not exists(select 1 from checkins k where k.client_id=a.id and k.at>now()-interval '14 days'))); end $$;

do $$ declare f regprocedure; begin for f in select oid::regprocedure from pg_proc where pronamespace='public'::regnamespace and proname like 'g\_%' loop
 execute format('revoke execute on function %s from public,anon',f); execute format('grant execute on function %s to authenticated',f); end loop; end $$;
notify pgrst,'reload schema';
