create table surge_private.recovery (
 owner_id uuid primary key references surge_private.players(owner_id) on delete cascade,
 digest text not null check (digest ~ '^[a-f0-9]{64}$')
);
alter table surge_private.recovery enable row level security;
revoke all on surge_private.recovery from public,anon,authenticated;
create function public.surge_recovery_key(account uuid, fingerprint text)
returns boolean language plpgsql security definer set search_path='' as $$
begin
 if account is null or auth.uid() is distinct from account then return false; end if;
 if (public.surge_profile('check',account=>account)->>'state') is distinct from 'ok' then return false; end if;
 if fingerprint is null then
   delete from surge_private.recovery where owner_id=account;
 else
   insert into surge_private.recovery(owner_id,digest) values(account,fingerprint)
   on conflict(owner_id) do update set digest=excluded.digest;
 end if;
 return true;
end;
$$;
revoke all on function public.surge_recovery_key(uuid,text) from public,anon,authenticated;
grant execute on function public.surge_recovery_key(uuid,text) to authenticated;
create function public.surge_consume_key(player text, fingerprint text)
returns uuid language sql security definer set search_path='' as $$
 delete from surge_private.recovery r using surge_private.players p
 where p.owner_id=r.owner_id and lower(p.handle)=lower(player) and r.digest=fingerprint
 returning r.owner_id;
$$;
revoke all on function public.surge_consume_key(text,text) from public,anon,authenticated;
grant execute on function public.surge_consume_key(text,text) to service_role;
