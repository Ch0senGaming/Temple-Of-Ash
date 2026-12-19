alter table surge_private.players drop constraint players_handle_check,
add constraint players_handle_check check (handle ~ '^(?!.*  )[A-Za-z0-9_][A-Za-z0-9_ ]{1,14}[A-Za-z0-9_]$');
create or replace function public.surge_profile(op text, requested text default null, expected bigint default null, payload jsonb default null, account uuid default null)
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
    if requested is distinct from registered or requested is null or requested !~ '^(?!.*  )[A-Za-z0-9_][A-Za-z0-9_ ]{1,14}[A-Za-z0-9_]$' then return jsonb_build_object('state','invalid');end if;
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
