-- Mate: kwafe duka, saka a Supabase > SQL Editor, sannan Run
create table profiles(
 id uuid primary key references auth.users on delete cascade,
 name text not null default 'Dalibi', school text default '', course text default '',
 level text default '', subject text default '', avatar text check(avatar ~ '^https://'),
 role text not null default 'student' check(role in('student','teacher','admin')),
 banned boolean not null default false, created_at timestamptz default now());

create function is_admin() returns boolean language sql security definer set search_path=public as
$$select exists(select 1 from profiles where id=auth.uid() and role='admin' and not banned)$$;
create function active() returns boolean language sql security definer set search_path=public as
$$select exists(select 1 from profiles where id=auth.uid() and not banned)$$;

create function new_user() returns trigger language plpgsql security definer set search_path=public as
$$begin insert into profiles(id,name,school) values(new.id,
 coalesce(new.raw_user_meta_data->>'name','Dalibi'),coalesce(new.raw_user_meta_data->>'school',''));
 return new; end$$;
create trigger on_signup after insert on auth.users for each row execute function new_user();

create table items(
 id bigint generated always as identity primary key,
 user_id uuid not null default auth.uid() references profiles on delete cascade,
 kind text not null check(kind in('post','hostel','roommate','material','question','room','reply','news')),
 title text default '', body text default '' check(length(body)<5000),
 price int check(price>=0), place text default '',
 img text check(img ~ '^https://'), link text check(link ~ '^https://'),
 parent bigint references items on delete cascade,
 approved boolean not null default true, created_at timestamptz default now());
create function set_approved() returns trigger language plpgsql as
$$begin new.approved := new.kind<>'hostel' or is_admin(); return new; end$$;
create trigger items_approved before insert on items for each row execute function set_approved();

create table likes(user_id uuid default auth.uid() references profiles on delete cascade,
 item_id bigint references items on delete cascade, primary key(user_id,item_id));
create table dms(id bigint generated always as identity primary key,
 sender uuid not null default auth.uid() references profiles on delete cascade,
 receiver uuid not null references profiles on delete cascade,
 body text not null check(length(body) between 1 and 2000), created_at timestamptz default now());

alter table profiles enable row level security;
alter table items enable row level security;
alter table likes enable row level security;
alter table dms enable row level security;

create policy p1 on profiles for select to authenticated using(true);
create policy p2 on profiles for update to authenticated using(id=auth.uid() and active());
revoke update on profiles from anon, authenticated;
grant update(name,school,course,level,subject,avatar) on profiles to authenticated;

create policy i1 on items for select to authenticated using(approved or user_id=auth.uid() or is_admin());
create policy i2 on items for insert to authenticated
 with check(user_id=auth.uid() and active() and (kind not in('room','news') or is_admin()));
create policy i3 on items for update to authenticated using(is_admin());
create policy i4 on items for delete to authenticated using(user_id=auth.uid() or is_admin());
create policy l1 on likes for select to authenticated using(true);
create policy l2 on likes for insert to authenticated with check(user_id=auth.uid() and active());
create policy l3 on likes for delete to authenticated using(user_id=auth.uid());
create policy d1 on dms for select to authenticated using(auth.uid() in(sender,receiver));
create policy d2 on dms for insert to authenticated with check(sender=auth.uid() and active());

create function admin_set(uid uuid, new_role text, ban boolean) returns void
language plpgsql security definer set search_path=public as
$$begin if not is_admin() then raise exception 'Admin kawai'; end if;
 update profiles set role=new_role, banned=ban where id=uid; end$$;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('media','media',true,10485760,array['image/jpeg','image/png','image/webp','application/pdf']);
create policy m1 on storage.objects for insert to authenticated
 with check(bucket_id='media' and (storage.foldername(name))[1]=auth.uid()::text and public.active());

-- BAYAN ka yi rajista a website, gudanar da wannan da email dinka:
-- update profiles set role='admin' where id=(select id from auth.users where email='KA@EMAIL.COM');
alter table items drop constraint items_kind_check;
alter table items add constraint items_kind_check check(kind in('post','story','rating','hostel','roommate','material','question','room','reply','news'));
alter table items add constraint rating_ok check(kind<>'rating' or (price between 1 and 5 and price is not null));
create unique index one_rating on items(user_id,place) where kind='rating';
update storage.buckets set allowed_mime_types=array['image/jpeg','image/png','image/webp','application/pdf','audio/mpeg','audio/mp4','audio/webm','audio/ogg','audio/aac','audio/amr','audio/3gpp','audio/wav','audio/x-m4a'] where id='media';
create table wallets(user_id uuid primary key references profiles on delete cascade,
 free int not null default 500, paid int not null default 0,
 day date not null default (now() at time zone 'Africa/Lagos')::date);
create table topups(id bigint generated always as identity primary key,
 user_id uuid not null default auth.uid() references profiles on delete cascade,
 amount int not null check(amount between 100 and 100000), sender text not null check(length(sender) between 2 and 100),
 status text not null default 'pending' check(status in('pending','approved','rejected')), created_at timestamptz default now());
create unique index one_pending on topups(user_id) where status='pending';
alter table wallets enable row level security;
alter table topups enable row level security;
create policy w1 on wallets for select to authenticated using(user_id=auth.uid());
create policy t1 on topups for select to authenticated using(user_id=auth.uid() or is_admin());
create policy t2 on topups for insert to authenticated with check(user_id=auth.uid() and status='pending' and active());

create function wallet(uid uuid) returns wallets language plpgsql security definer set search_path=public as
$$declare w wallets; d date := (now() at time zone 'Africa/Lagos')::date;
begin insert into wallets(user_id) values(uid) on conflict do nothing;
 update wallets set free=case when day<d then 500 else free end, day=d where user_id=uid returning * into w;
 return w; end$$;
revoke execute on function wallet(uuid) from public, anon, authenticated;
create function my_credit() returns wallets language sql security definer set search_path=public as
$$select * from wallet(auth.uid())$$;

-- FARASHI: post da sauransu 20, amsa da sako 5
create function charge() returns trigger language plpgsql security definer set search_path=public as
$$declare c int := 5; w wallets;
begin
 if is_admin() then return new; end if;
 if tg_table_name='items' then
  if new.kind='rating' then return new; end if;
  if new.kind<>'reply' then c := 20; end if;
 end if;
 w := wallet(auth.uid());
 if w.free+w.paid<c then raise exception 'MateCredit dinka ya kare. Kara credit ko ka jira gobe.'; end if;
 update wallets set free=free-least(free,c), paid=paid-(c-least(free,c)) where user_id=w.user_id;
 return new; end$$;
create trigger charge_items before insert on items for each row execute function charge();
create trigger charge_dms before insert on dms for each row execute function charge();

create function review_topup(tid bigint, yes boolean) returns void language plpgsql security definer set search_path=public as
$$declare t topups;
begin if not is_admin() then raise exception 'Admin kawai'; end if;
 update topups set status=case when yes then 'approved' else 'rejected' end where id=tid and status='pending' returning * into t;
 if t.id is not null and yes then perform wallet(t.user_id);
  update wallets set paid=paid+t.amount where user_id=t.user_id; end if; end$$;
