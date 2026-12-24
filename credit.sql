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
