-- Nguyen Ngoc Family Tree V1.0; deploy to a dedicated Supabase project only.
-- No production data, credentials or changes to any club tables.
begin;
create schema clan_private;
revoke all on schema clan_private from public, anon, authenticated;
grant usage on schema clan_private to authenticated;
create table clan_private.admins(user_id uuid primary key references auth.users(id) on delete cascade);
create table clan_private.settings(id int primary key check(id=1), seed_open boolean not null default true);
insert into clan_private.settings values(1,true);
create table clan_private.people(id uuid primary key default gen_random_uuid(),user_id uuid unique references auth.users(id) on delete set null,full_name text not null check(length(full_name) between 1 and 200),birth_year int,death_year int,generation int check(generation between 1 and 200),branch text not null default '',biography text not null default '',source text not null,check(birth_year is null or death_year is null or birth_year<=death_year));
create table clan_private.links(id uuid primary key default gen_random_uuid(),from_id uuid not null references clan_private.people(id),to_id uuid not null references clan_private.people(id),kind text not null check(kind in ('parent','adoptive_parent','spouse','sibling')),check(from_id<>to_id),unique(from_id,to_id,kind));
create table clan_private.requests(id uuid primary key default gen_random_uuid(),author_id uuid not null references auth.users(id),verifier_id uuid references auth.users(id),kind text not null check(kind in ('join','add','update','relation','history')),status text not null check(status in ('awaiting_relative','awaiting_admin','approved','changes','rejected')),payload jsonb not null,target_id uuid references clan_private.people(id),confirmed_at timestamptz,reviewed_by uuid references auth.users(id),review_note text not null default '',created_at timestamptz not null default now());
create unique index clan_pending_join on clan_private.requests(author_id) where kind='join' and status in ('awaiting_relative','awaiting_admin');
create index clan_requests_author on clan_private.requests(author_id);
create index clan_requests_verifier on clan_private.requests(verifier_id);
create table clan_private.history(id uuid primary key default gen_random_uuid(),title text not null,body text not null,source text not null,request_id uuid unique not null references clan_private.requests(id),created_at timestamptz default now());
alter table clan_private.admins enable row level security;
alter table clan_private.settings enable row level security;
alter table clan_private.people enable row level security;
alter table clan_private.links enable row level security;
alter table clan_private.requests enable row level security;
alter table clan_private.history enable row level security;
revoke all on all tables in schema clan_private from public,anon,authenticated;
create function clan_private.dispatch(x jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
declare uid uuid:=auth.uid(); adm boolean; me uuid; seed boolean; act text:=x->>'action'; k text:=x->>'kind'; dec text:=x->>'decision'; r clan_private.requests%rowtype; p jsonb:=coalesce(x->'payload','{}'); target uuid; verifier uuid; nid uuid; firstid uuid; f uuid; t uuid; rel text; st text; nm text; byear int; dyear int; gen int; br text; bio text; src text; cyc boolean;
begin
if uid is null or not exists(select 1 from auth.users where id=uid and email_confirmed_at is not null) then raise exception 'Cần xác thực email'; end if;
select exists(select 1 from clan_private.admins where user_id=uid) into adm;
select id into me from clan_private.people where user_id=uid;
select seed_open into seed from clan_private.settings where id=1 for update;
if act='close_seed' then
 if not adm then raise exception 'Không có quyền'; end if;
 if exists(select 1 from clan_private.requests where kind='join' and verifier_id is null and status='awaiting_admin') then raise exception 'Cần xử lý hồ sơ hạt nhân trước';end if;
 update clan_private.settings set seed_open=false where id=1;
elsif act='submit' then
 if k is null or k not in ('join','add','update','relation','history') then raise exception 'Loại đề nghị không hợp lệ';end if;
 if k='join' and me is not null then raise exception 'Đã có hồ sơ';end if;
 if k<>'join' and not adm and me is null then raise exception 'Chưa được duyệt';end if;
 if jsonb_typeof(p)<>'object' or length(p::text)>28000 then raise exception 'Hồ sơ quá dài';end if;
 nm:=trim(coalesce(p->>'full_name',''));src:=trim(coalesce(p->>'source',''));br:=trim(coalesce(p->>'branch',''));bio:=coalesce(p->>'biography','');
 byear:=nullif(p->>'birth_year','')::int;dyear:=nullif(p->>'death_year','')::int;gen:=nullif(p->>'generation','')::int;
 if length(src) not between 1 and 1500 or length(br)>120 or length(bio)>6000 then raise exception 'Kiểm tra nguồn hoặc độ dài hồ sơ';end if;
 if k in ('join','add','update') and length(nm) not between 1 and 200 then raise exception 'Nhập họ tên';end if;
 if (byear is not null and byear not between 1 and extract(year from now())::int) or (dyear is not null and dyear not between 1 and extract(year from now())::int) or (byear>dyear) or (gen is not null and gen not between 1 and 200) then raise exception 'Kiểm tra năm sinh/mất hoặc đời';end if;
 rel:=nullif(p->>'relation','');if rel is not null and rel not in ('child','parent','spouse','sibling','adopted_child','adoptive_parent') then raise exception 'Quan hệ không hợp lệ';end if;
 target:=nullif(p->>'target_id','')::uuid;st:='awaiting_admin';
 if k='join' then
  target:=null;
  if coalesce(trim(p->>'verifier_email'),'')<>'' then
   select a.id,a.user_id into target,verifier from clan_private.people a join auth.users u on u.id=a.user_id where lower(u.email)=lower(trim(p->>'verifier_email')) and a.user_id<>uid and u.email_confirmed_at is not null;
   if verifier is null or rel is null then raise exception 'Không tìm được người xác nhận hoặc thiếu quan hệ';end if;
   st:='awaiting_relative';
  elsif not seed or rel is not null then raise exception 'Cần người thân xác nhận';
  end if;
 end if;
 if target is not null and not exists(select 1 from clan_private.people where id=target) then raise exception 'Hồ sơ liên quan không tồn tại';end if;
 if k='add' and ((not adm and target is null) or (target is not null and rel is null) or (target is null and rel is not null)) then raise exception 'Chọn người thân và quan hệ';end if;
 if k='update' and target is null then raise exception 'Chọn hồ sơ cần cập nhật';end if;
 if k='relation' then
  firstid:=case when adm then nullif(p->>'first_id','')::uuid else me end;
  if firstid is null or target is null or rel is null or firstid=target or not exists(select 1 from clan_private.people where id=firstid) then raise exception 'Chọn hai hồ sơ và quan hệ';end if;
 end if;
 if k='history' and (length(trim(coalesce(p->>'title',''))) not between 1 and 200 or length(trim(coalesce(p->>'body',''))) not between 1 and 15000) then raise exception 'Nhập tiêu đề và nội dung';end if;
 p:=jsonb_build_object('full_name',nm,'birth_year',byear,'death_year',dyear,'generation',gen,'branch',br,'biography',bio,'source',src,'relation',rel,'first_id',firstid,'title',p->>'title','body',p->>'body');
 insert into clan_private.requests(author_id,verifier_id,kind,status,payload,target_id) values(uid,verifier,k,st,p,target);
elsif act in ('confirm','review') then
 if dec is null or dec not in ('approve','changes','reject') or length(coalesce(x->>'note',''))>2000 then raise exception 'Quyết định không hợp lệ';end if;
 select * into r from clan_private.requests where id=(x->>'id')::uuid for update;
 if not found then raise exception 'Không có đề nghị';end if;
 if act='confirm' then
  if me is null or r.verifier_id is distinct from uid or r.target_id is distinct from me or r.status<>'awaiting_relative' then raise exception 'Không có quyền xác nhận';end if;
  update clan_private.requests set status=case when dec='approve' then 'awaiting_admin' else 'changes' end,confirmed_at=case when dec='approve' then now() else null end,review_note=coalesce(x->>'note','') where id=r.id;
 else
  if not adm or r.status<>'awaiting_admin' then raise exception 'Không có quyền hoặc chưa đủ điều kiện';end if;
  if dec<>'approve' then
   update clan_private.requests set status=case when dec='reject' then 'rejected' else 'changes' end,reviewed_by=uid,review_note=coalesce(x->>'note','') where id=r.id;
  else
   if r.kind='join' and ((r.verifier_id is not null and r.confirmed_at is null) or (r.verifier_id is null and not seed)) then raise exception 'Thiếu xác nhận';end if;
   p:=r.payload;rel:=p->>'relation';target:=r.target_id;
   if r.kind in ('join','add') then
    insert into clan_private.people(user_id,full_name,birth_year,death_year,generation,branch,biography,source) values(case when r.kind='join' then r.author_id else null end,p->>'full_name',(p->>'birth_year')::int,(p->>'death_year')::int,(p->>'generation')::int,p->>'branch',p->>'biography',p->>'source') returning id into nid;
   elsif r.kind='update' then
    update clan_private.people set full_name=p->>'full_name',birth_year=(p->>'birth_year')::int,death_year=(p->>'death_year')::int,generation=(p->>'generation')::int,branch=p->>'branch',biography=p->>'biography',source=p->>'source' where id=target;
   elsif r.kind='history' then
    insert into clan_private.history(title,body,source,request_id) values(p->>'title',p->>'body',p->>'source',r.id);
   elsif r.kind='relation' then nid:=(p->>'first_id')::uuid;
   end if;
   if nid is not null and target is not null and rel is not null then
    f:=nid;t:=target;
    if rel in ('child','adopted_child') then f:=target;t:=nid;rel:=case when rel='child' then 'parent' else 'adoptive_parent' end;
    elsif rel in ('spouse','sibling') then f:=least(nid,target);t:=greatest(nid,target);end if;
    if f=t then raise exception 'Quan hệ tự tham chiếu';end if;
    if rel in ('parent','adoptive_parent') then
     with recursive descendants(id) as (select t union select l.to_id from clan_private.links l join descendants d on l.from_id=d.id where l.kind in ('parent','adoptive_parent')) select exists(select 1 from descendants where id=f) into cyc;
     if cyc then raise exception 'Quan hệ tạo vòng lặp';end if;
    end if;
    insert into clan_private.links(from_id,to_id,kind) values(f,t,rel) on conflict do nothing;
   end if;
   update clan_private.requests set status='approved',reviewed_by=uid,review_note=coalesce(x->>'note','') where id=r.id;
  end if;
 end if;
elsif act is distinct from 'read' then raise exception 'Thao tác không hợp lệ';end if;
select seed_open into seed from clan_private.settings where id=1;
select id into me from clan_private.people where user_id=uid;
return jsonb_build_object('admin',adm,'member',me is not null,'person_id',me,'me_id',uid,'seed_open',seed,
'people',case when adm or me is not null then (select coalesce(jsonb_agg(to_jsonb(a)-'user_id' order by a.generation nulls last,a.full_name),'[]') from clan_private.people a) else '[]'::jsonb end,
'links',case when adm or me is not null then (select coalesce(jsonb_agg(l),'[]') from clan_private.links l) else '[]'::jsonb end,
'history',case when adm or me is not null then (select coalesce(jsonb_agg(h order by created_at desc),'[]') from clan_private.history h) else '[]'::jsonb end,
'requests',(select coalesce(jsonb_agg(to_jsonb(q)||jsonb_build_object('author_email',case when adm then u.email else null end,'target_name',a.full_name) order by q.created_at desc),'[]') from (select * from clan_private.requests where adm or author_id=uid or verifier_id=uid order by created_at desc limit 500) q join auth.users u on u.id=q.author_id left join clan_private.people a on a.id=q.target_id));
end $$;
revoke all on function clan_private.dispatch(jsonb) from public,anon,authenticated;
grant execute on function clan_private.dispatch(jsonb) to authenticated;
create function public.clan_dispatch(x jsonb) returns jsonb language sql security invoker set search_path='' as $$ select clan_private.dispatch(x) $$;
revoke all on function public.clan_dispatch(jsonb) from public,anon,authenticated;
grant execute on function public.clan_dispatch(jsonb) to authenticated;
commit;
-- Bootstrap only after email verification, from SQL editor, replacing placeholder:
-- insert into clan_private.admins(user_id) select id from auth.users where lower(email)=lower('<verified admin email>') and email_confirmed_at is not null;
