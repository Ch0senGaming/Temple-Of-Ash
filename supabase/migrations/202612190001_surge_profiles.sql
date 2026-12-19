-- Run once in the game's Supabase project. Keep the profile table private.
begin;
create schema if not exists surge_private;
revoke all on schema surge_private from public, anon, authenticated;
create table surge_private.players (
  owner_id uuid primary key references auth.users(id) on delete cascade,
  handle text not null check (handle ~ '^[A-Za-z0-9_]{3,16}$'),
  active_since timestamptz not null,
  active_sid uuid not null,
  revision bigint not null default 1,
  progress jsonb not null check(jsonb_typeof(progress)='object' and octet_length(progress::text)<=524288)
);
create unique index player_handle_unique on surge_private.players(lower(handle));
alter table surge_private.players enable row level security;
revoke all on surge_private.players from anon,authenticated,public;

-- Never accept a client-supplied user ID. Even unexpired tokens must belong to
-- the current session. Only the most recent login may read/write game data.
create function public.surge_profile(op text, requested text default null, expected bigint default null, payload jsonb default null, account uuid default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  uid uuid := auth.uid();
  sid uuid := (auth.jwt()->>'session_id')::uuid;
  registered text := auth.jwt()->'app_metadata'->>'surge_handle';
  started timestamptz;
  rowdata surge_private.players%rowtype;
begin
  if registered is null or uid is null or sid is null then raise exception 'sign_in_required'; end if;
  if account is not null and account<>uid then return jsonb_build_object('state','replaced');end if;
  perform pg_advisory_xact_lock(hashtextextended(uid::text,0));
  if sid is distinct from (select id from auth.sessions where user_id=uid order by created_at desc,id desc limit 1)
  then return jsonb_build_object('state','replaced'); end if;
  select created_at into started from auth.sessions where id=sid and user_id=uid;
  if started is null then return jsonb_build_object('state','replaced');end if;
  select * into rowdata from surge_private.players where owner_id=uid for update;
  if rowdata.owner_id is not null and rowdata.active_sid<>sid then
    if (started,sid)<=(rowdata.active_since,rowdata.active_sid) then
      return jsonb_build_object('state','replaced');
    end if;
    update surge_private.players set active_sid=sid,active_since=started where owner_id=uid;
  end if;
  if op='create' and rowdata.owner_id is null then
    if requested is distinct from registered or requested is null or requested !~ '^[A-Za-z0-9_]{3,16}$' then return jsonb_build_object('state','invalid');end if;
    begin
      insert into surge_private.players(owner_id,handle,progress,active_sid,active_since) values(uid,requested,payload,sid,started) returning * into rowdata;
    exception when unique_violation then return jsonb_build_object('state','taken');
    end;
  elsif rowdata.owner_id is null then return jsonb_build_object('state','new','handle',registered);
  elsif op='save' then
    if rowdata.revision is distinct from expected then return jsonb_build_object('state','conflict'); end if;
    update surge_private.players set progress=payload,revision=revision+1 where owner_id=uid returning * into rowdata;
  elsif op not in ('load','check','create') then raise exception 'unknown_operation';
  end if;
  return jsonb_build_object('state','ok','account',uid,'handle',rowdata.handle,'revision',rowdata.revision,
    'progress',case when op in ('load','create') then rowdata.progress end);
end;
$$;
revoke all on function public.surge_profile(text,text,bigint,jsonb,uuid) from public,anon;
grant execute on function public.surge_profile(text,text,bigint,jsonb,uuid) to authenticated;
-- Bound account creation on the free tier. No IP addresses retained.
create table surge_private.signup_limits (hour_start timestamptz primary key, attempts int not null);
alter table surge_private.signup_limits enable row level security;
revoke all on surge_private.signup_limits from public,anon,authenticated;
create function public.surge_signup_slot() returns boolean language plpgsql security definer set search_path='' as $$
declare n int;
begin
  insert into surge_private.signup_limits as l values(date_trunc('hour',now()),1)
    on conflict(hour_start) do update set attempts=l.attempts+1 where l.attempts<100 returning attempts into n;
  return n is not null;
end;
$$;
revoke all on function public.surge_signup_slot() from public,anon,authenticated;
grant execute on function public.surge_signup_slot() to service_role;
commit;
