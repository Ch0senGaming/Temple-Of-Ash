-- Opt-in only. Return fixed cosmetic IDs and counters, never the save or arbitrary strings.
create or replace function surge_private.profile_card(save jsonb)
returns jsonb language plpgsql immutable set search_path='' as $$
declare
 p jsonb; j jsonb; field text; result jsonb;
begin
 p := (save->>'chosenPowerSurge.mastery.v1')::jsonb->'identity';
 if p->'shareCard' is distinct from 'true'::jsonb then return null; end if;
 j := (save->>'chosenPowerSurge.codex.1')::jsonb;
 result := jsonb_build_object(
   'hero',case when p->>'hero' in ('chosen','ember','levi') then p->>'hero' end,
   'look',case when p->>'look' ~ '^[0-5]$' then (p->>'look')::int end,
   'title',case when p->>'honor' ~ '^[0-6]$' then (p->>'honor')::int end,
   'rush',case when p->>'rushBest' ~ '^[0-9]{1,9}$' then (p->>'rushBest')::int end);
 foreach field in array array['bosses','kills','peakSurvival','peakRanked','combo'] loop
   if j->>field ~ '^[0-9]{1,9}$' then result:=result||jsonb_build_object(field,(j->>field)::int);end if;
 end loop;
 return result;
exception when data_exception then return null;
end;
$$;
revoke all on function surge_private.profile_card(jsonb) from public,anon,authenticated;

create or replace function public.surge_board(kind text, period text) returns jsonb
language sql stable security definer set search_path='' as $$
 with clock as (select date_trunc('week',now() at time zone 'UTC')::date as wk),
 medals as (
   select player,row_number() over(order by value desc,achieved,player) as medal
   from surge_private.records,clock where week=wk-7 and category='survival'
   order by value desc,achieved,player limit 100
 ), best as (
   select distinct on (player) player,value,stage,total,build,achieved from surge_private.records,clock
   where category=kind and (period='all' or period='week' and week=wk or period='last' and week=wk-7)
   order by player,value desc,achieved
 ), ranked as (
   select *,row_number() over(order by value desc,achieved,player) as pos from best
 )
 select coalesce(jsonb_agg(jsonb_build_object('rank',pos,'name',p.handle,'result',abs(value),'wave',stage,
   'card',surge_private.profile_card(p.progress),'kills',total,'build',build,'medal',medal,'mine',r.player=auth.uid()) order by pos),'[]')
 from ranked r join surge_private.players p on p.owner_id=r.player left join medals m on m.player=r.player
 where pos<=100 or r.player=auth.uid()
$$;
revoke all on function public.surge_board(text,text) from public;
grant execute on function public.surge_board(text,text) to authenticated,anon;
