-- =====================================================================
-- ShelfWise database schema v2  (run once in Supabase -> SQL Editor)
-- Roles:  Super Admin  = profiles.role = 'super_admin'  (full access)
--         Store Manager = store_members.role = 'manager' (normal admin: stock + accounts of own store(s))
--         Staff         = store_members.role = 'staff'   (uses the mobile app for own store)
-- If you ran the OLD schema before, uncomment this reset block first:
-- drop table if exists public.products, public.store_secrets, public.store_members,
--   public.stores, public.facilities, public.profiles cascade;
-- =====================================================================

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text,
  full_name text,
  phone text,
  role text not null default 'member' check (role in ('member','super_admin')),
  created_at timestamptz not null default now()
);

create table public.stores (            -- one row = one outlet
  id uuid primary key default gen_random_uuid(),
  name text not null,
  address text not null default '',
  phone text,
  created_at timestamptz not null default now()
);

create table public.store_secrets (     -- join code, visible to managers + super admin only
  store_id uuid primary key references public.stores(id) on delete cascade,
  join_code text not null unique default upper(substr(md5(random()::text || clock_timestamp()::text), 1, 6))
);

create table public.store_members (     -- who belongs to which outlet, and as what
  store_id uuid not null references public.stores(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null default 'staff' check (role in ('staff','manager')),
  created_at timestamptz not null default now(),
  primary key (store_id, user_id)
);

create table public.products (
  id uuid primary key default gen_random_uuid(),
  store_id uuid not null references public.stores(id) on delete cascade,
  created_by uuid default auth.uid() references auth.users(id) on delete set null,
  name text not null,
  category text not null default 'Other',
  quantity integer not null default 0 check (quantity >= 0),
  unit text not null default 'pcs',
  unit_cost numeric(10,2) not null default 0 check (unit_cost >= 0),
  expiry_date date not null,
  image_url text,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index products_store_idx on public.products(store_id);
create index products_expiry_idx on public.products(expiry_date);

create table public.facilities (        -- locations: only Super Admin may edit
  id uuid primary key default gen_random_uuid(),
  name text not null,
  type text not null check (type in ('food_bank','recycling','disposal','supplier')),
  address text not null default '',
  lat double precision not null,
  lng double precision not null,
  phone text,
  created_at timestamptz not null default now()
);

-- ---------- helper functions (SECURITY DEFINER avoids RLS recursion) ----------
create or replace function public.is_super_admin() returns boolean
language sql security definer stable set search_path = public as $$
  select exists (select 1 from profiles where id = auth.uid() and role = 'super_admin');
$$;
create or replace function public.is_store_member(sid uuid) returns boolean
language sql security definer stable set search_path = public as $$
  select exists (select 1 from store_members where store_id = sid and user_id = auth.uid());
$$;
create or replace function public.is_store_manager(sid uuid) returns boolean
language sql security definer stable set search_path = public as $$
  select exists (select 1 from store_members where store_id = sid and user_id = auth.uid() and role = 'manager');
$$;
-- does the caller manage a store that this user belongs to?
create or replace function public.manages_user(uid uuid) returns boolean
language sql security definer stable set search_path = public as $$
  select exists (select 1 from store_members t join store_members m on m.store_id = t.store_id
                 where t.user_id = uid and m.user_id = auth.uid() and m.role = 'manager');
$$;
-- ... and is that user plain staff (managers may edit staff, not other managers)?
create or replace function public.manages_staff(uid uuid) returns boolean
language sql security definer stable set search_path = public as $$
  select uid <> auth.uid() and exists (select 1 from store_members t join store_members m on m.store_id = t.store_id
                 where t.user_id = uid and t.role = 'staff' and m.user_id = auth.uid() and m.role = 'manager');
$$;

-- ---------- triggers ----------
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, email, full_name, phone)
  values (new.id, new.email, new.raw_user_meta_data->>'full_name', new.raw_user_meta_data->>'phone');
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

create or replace function public.handle_new_store() returns trigger
language plpgsql security definer set search_path = public as $$
begin insert into public.store_secrets (store_id) values (new.id); return new; end $$;
create trigger on_store_created after insert on public.stores
  for each row execute function public.handle_new_store();

-- only a Super Admin can change roles; nobody can change the login-email copy
create or replace function public.protect_profile() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null then
    if new.role is distinct from old.role and not public.is_super_admin() then
      raise exception 'Only a Super Admin can change roles';
    end if;
    new.email := old.email;
  end if;
  return new;
end $$;
create trigger protect_profile_trg before update on public.profiles
  for each row execute function public.protect_profile();

-- ---------- Row Level Security ----------
alter table public.profiles enable row level security;
alter table public.stores enable row level security;
alter table public.store_secrets enable row level security;
alter table public.store_members enable row level security;
alter table public.products enable row level security;
alter table public.facilities enable row level security;

-- profiles: everyone sees/edits self; Super Admin all; Manager sees own-store accounts, edits staff
create policy "profiles read" on public.profiles for select
  using (id = auth.uid() or public.is_super_admin() or public.manages_user(id));
create policy "profiles update" on public.profiles for update
  using (id = auth.uid() or public.is_super_admin() or public.manages_staff(id))
  with check (id = auth.uid() or public.is_super_admin() or public.manages_staff(id));

-- stores: members see their stores; only Super Admin creates/edits/deletes
create policy "stores read" on public.stores for select using (public.is_store_member(id) or public.is_super_admin());
create policy "stores write" on public.stores for all using (public.is_super_admin()) with check (public.is_super_admin());

create policy "secrets read" on public.store_secrets for select
  using (public.is_store_manager(store_id) or public.is_super_admin());
create policy "secrets write" on public.store_secrets for update
  using (public.is_super_admin()) with check (public.is_super_admin());

-- accounts of a store: Manager can add/remove STAFF only; only Super Admin appoints managers
create policy "members read" on public.store_members for select
  using (user_id = auth.uid() or public.is_store_manager(store_id) or public.is_super_admin());
create policy "members insert" on public.store_members for insert
  with check (public.is_super_admin() or (public.is_store_manager(store_id) and role = 'staff'));
create policy "members update" on public.store_members for update
  using (public.is_super_admin()) with check (public.is_super_admin());
create policy "members delete" on public.store_members for delete
  using (public.is_super_admin() or (public.is_store_manager(store_id) and role = 'staff' and user_id <> auth.uid()));

-- stock: any member of the store (and Super Admin)
create policy "stock all" on public.products for all
  using (public.is_store_member(store_id) or public.is_super_admin())
  with check (public.is_store_member(store_id) or public.is_super_admin());

-- locations: everyone logged in can read, ONLY Super Admin can edit
create policy "facilities read" on public.facilities for select to authenticated using (true);
create policy "facilities write" on public.facilities for all
  using (public.is_super_admin()) with check (public.is_super_admin());

-- ---------- RPC functions called by the app / admin panel ----------
create or replace function public.join_store(p_code text) returns uuid
language plpgsql security definer set search_path = public as $$
declare sid uuid;
begin
  if auth.uid() is null then raise exception 'Not logged in'; end if;
  select store_id into sid from store_secrets where join_code = upper(trim(p_code));
  if sid is null then raise exception 'Invalid store code'; end if;
  insert into store_members (store_id, user_id, role) values (sid, auth.uid(), 'staff') on conflict do nothing;
  return sid;
end $$;

create or replace function public.add_member_by_email(p_store uuid, p_email text, p_role text default 'staff') returns text
language plpgsql security definer set search_path = public as $$
declare uid uuid;
begin
  if not (public.is_super_admin() or (public.is_store_manager(p_store) and p_role = 'staff')) then
    raise exception 'Not allowed: only a Super Admin can appoint a Store Manager';
  end if;
  select id into uid from profiles where lower(email) = lower(trim(p_email));
  if uid is null then raise exception 'No account with that email. Ask the person to register in the app first.'; end if;
  if public.is_super_admin() then
    insert into store_members (store_id, user_id, role) values (p_store, uid, p_role)
      on conflict (store_id, user_id) do update set role = excluded.role;
  else
    insert into store_members (store_id, user_id, role) values (p_store, uid, p_role) on conflict do nothing;
  end if;
  return 'Account added';
end $$;

-- contact list shown in the app sidebar: this store's managers + all super admins
create or replace function public.store_contacts(p_store uuid)
returns table (full_name text, email text, phone text, role_label text)
language plpgsql security definer set search_path = public as $$
begin
  if not (public.is_store_member(p_store) or public.is_super_admin()) then raise exception 'Not allowed'; end if;
  return query
    select p.full_name, p.email, p.phone, 'Store Manager'::text
      from store_members m join profiles p on p.id = m.user_id
     where m.store_id = p_store and m.role = 'manager'
    union all
    select p.full_name, p.email, p.phone, 'Super Admin'::text from profiles p where p.role = 'super_admin';
end $$;

-- ---------- storage for product photos ----------
insert into storage.buckets (id, name, public) values ('product-images', 'product-images', true)
  on conflict (id) do nothing;
create policy "images: public read" on storage.objects for select using (bucket_id = 'product-images');
create policy "images: insert own folder" on storage.objects for insert to authenticated
  with check (bucket_id = 'product-images' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "images: update own folder" on storage.objects for update to authenticated
  using (bucket_id = 'product-images' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "images: delete own folder" on storage.objects for delete to authenticated
  using (bucket_id = 'product-images' and (storage.foldername(name))[1] = auth.uid()::text);

-- ---------- SAMPLE locations (Kuching area). Replace via the Admin Panel. ----------
insert into public.facilities (name, type, address, lat, lng, phone) values
 ('Sample Food Bank (replace me)', 'food_bank', 'Kuching, Sarawak', 1.5600, 110.3440, null),
 ('Sample Recycling Point',        'recycling', 'Kuching, Sarawak', 1.5480, 110.3700, null),
 ('Sample Waste Disposal Centre',  'disposal',  'Kuching, Sarawak', 1.5300, 110.3500, null),
 ('Sample Wholesale Supplier',     'supplier',  'Kuching, Sarawak', 1.5750, 110.3300, null);

-- =====================================================================
-- AFTER registering your own account in the app, make it the Super Admin:
-- update public.profiles set role = 'super_admin' where email = 'your@email.com';
-- Then log in to the Admin Panel -> create stores -> appoint Store Managers.
-- =====================================================================
