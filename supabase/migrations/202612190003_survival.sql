-- Public results contain only the registered handle and the selected fighter's build.
create table surge_private.attempts(
 player uuid primary key references surge_private.players(owner_id) on delete cascade,
 sid uuid not null, ticket uuid not null default gen_random_uuid(), hero text not null,
 stage int not null default 1, started timestamptz default now(), opened timestamptz default now(),
 total int default 0, points int default 0
);
create table surge_private.records(
 player uuid references surge_private.players(owner_id) on delete cascade,
 category text, week date, value int not null, stage int not null, total int not null,
 achieved timestamptz not null default now(), build jsonb not null,
 primary key(player,category,week)
);
create index records_order on surge_private.records(category,week,value desc,achieved);
alter table surge_private.attempts enable row level security;
alter table surge_private.records enable row level security;
revoke all on surge_private.attempts,surge_private.records from public,anon,authenticated;

create function public.surge_rank(action text, run_id uuid default null, round_no int default null,
 defeated int default null, chain int default null, fighter text default null, outfit jsonb default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 u uuid:=auth.uid(); session uuid:=(auth.jwt()->>'session_id')::uuid;
 r surge_private.attempts%rowtype;
 boss boolean; expected int; ms int; item text; i int; card jsonb; event text; result int;
 wk date:=date_trunc('week',now() at time zone 'UTC')::date;
begin
 if public.surge_profile('check')->>'state' is distinct from 'ok' then raise exception 'inactive';end if;
 if action='start' and fighter in ('chosen','ember','levi') then
   insert into surge_private.attempts(player,sid,hero) values(u,session,fighter)
   on conflict(player) do update set sid=session,ticket=gen_random_uuid(),hero=fighter,stage=1,
    started=now(),opened=now(),total=0,points=0 returning * into r;
   return jsonb_build_object('ticket',r.ticket);
 end if;
 select * into r from surge_private.attempts where player=u and sid=session and ticket=run_id for update;
 if not found or r.stage is distinct from round_no or now()-r.started>interval '24 hours'
    or r.started < (wk::timestamp at time zone 'UTC') then raise exception 'expired_or_out_of_order';end if;
 if action='open' and r.opened is null then
   update surge_private.attempts set opened=now() where player=u;
   return '{"ok":true}';
 end if;
 if action is distinct from 'clear' or r.opened is null then raise exception 'invalid_clear';end if;
 boss:=round_no%5=0 and round_no not in (25,35);
 expected:=case when boss then case when round_no>=75 then 3 when round_no>=50 then 2 else 1 end
   else least(3+round_no*95/100,case when round_no>=100 then 16 when round_no>=50 then 14 when round_no>=25 then 13 else 12 end) end;
 ms:=floor(extract(epoch from now()-r.opened)*1000);
 if defeated is distinct from r.total+expected or ms<greatest(300,(expected-1)*110)
   or chain is null or chain<0 or chain>least(5000,defeated*100,ceil(extract(epoch from now()-r.started)*120)+30)
   then raise exception 'invalid_result';end if;
 if outfit is null or octet_length(outfit::text)>500 or jsonb_array_length(outfit->'gear') is distinct from 5
   or coalesce(outfit->>'look','') !~ '^[0-5]$' or coalesce(outfit->>'sigil','') !~ '^[0-6]$'
   or coalesce(outfit->>'level','') !~ '^([1-9]|[1-4][0-9]|50)$' then raise exception 'invalid_card';end if;
 for i in 0..4 loop
   item:=outfit->'gear'->>i;
   if item is not null and item !~ ('^'||i||'-[0-4]-[0-6](-[0-8])?$') then raise exception 'invalid_gear';end if;
 end loop;
 card:=jsonb_build_object('hero',r.hero,'level',(outfit->>'level')::int,'look',(outfit->>'look')::int,
   'sigil',(outfit->>'sigil')::int,'gear',outfit->'gear');
 r.points:=r.points+500+expected*(case when boss then 1500 else 100 end);
 update surge_private.attempts set points=r.points,total=defeated,stage=round_no+1,opened=null where player=u;
 foreach event in array array['survival','combo','boss'] loop
   if event='boss' and (not boss or round_no>=50) then continue;end if;
   if event='combo' and chain=0 then continue;end if;
   result:=case event when 'survival' then r.points when 'combo' then chain else -ms end;
   insert into surge_private.records as old(player,category,week,value,stage,total,build)
    values(u,event,wk,result,round_no,defeated,card)
   on conflict(player,category,week) do update set value=result,stage=round_no,total=defeated,build=card,achieved=now()
     where old.value<result;
 end loop;
 return jsonb_build_object('points',r.points);
end;
$$;
revoke all on function public.surge_rank(text,uuid,int,int,int,text,jsonb) from public,anon;
grant execute on function public.surge_rank(text,uuid,int,int,int,text,jsonb) to authenticated;

create function public.surge_board(kind text, period text) returns jsonb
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
   'kills',total,'build',build,'medal',medal,'mine',r.player=auth.uid()) order by pos),'[]')
 from ranked r join surge_private.players p on p.owner_id=r.player left join medals m on m.player=r.player
 where pos<=100 or r.player=auth.uid()
$$;
revoke all on function public.surge_board(text,text) from public;
grant execute on function public.surge_board(text,text) to authenticated,anon;
