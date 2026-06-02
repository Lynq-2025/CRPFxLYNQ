-- Manager auth schema + RLS + login-key claim RPC
-- Executed already on project: oukptbvzxwclvykdxctt

create extension if not exists pgcrypto;

create table if not exists public.manager_login_keys (
  login_key text primary key,
  email text unique not null,
  member_id text unique not null,
  full_name text not null,
  phone text,
  is_active boolean not null default true,
  used_by uuid unique,
  used_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.manager_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  email text unique not null,
  full_name text not null,
  member_id text unique not null,
  phone text,
  profile_image_url text not null,
  phone_otp_enabled boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists manager_profiles_set_updated_at on public.manager_profiles;
create trigger manager_profiles_set_updated_at
before update on public.manager_profiles
for each row execute procedure public.set_updated_at();

alter table public.manager_login_keys enable row level security;
alter table public.manager_profiles enable row level security;

drop policy if exists "no_select_login_keys" on public.manager_login_keys;
create policy "no_select_login_keys"
on public.manager_login_keys
for select
to authenticated
using (false);

drop policy if exists "no_write_login_keys" on public.manager_login_keys;
create policy "no_write_login_keys"
on public.manager_login_keys
for all
to authenticated
using (false)
with check (false);

drop policy if exists "read_own_profile" on public.manager_profiles;
create policy "read_own_profile"
on public.manager_profiles
for select
to authenticated
using (auth.uid() = user_id);

drop policy if exists "insert_own_profile" on public.manager_profiles;
create policy "insert_own_profile"
on public.manager_profiles
for insert
to authenticated
with check (auth.uid() = user_id);

drop policy if exists "update_own_profile" on public.manager_profiles;
create policy "update_own_profile"
on public.manager_profiles
for update
to authenticated
using (auth.uid() = user_id)
with check (auth.uid() = user_id);

insert into storage.buckets (id, name, public)
values ('manager-profile-images', 'manager-profile-images', true)
on conflict (id) do nothing;

drop policy if exists "profile_images_read" on storage.objects;
create policy "profile_images_read"
on storage.objects
for select
to authenticated
using (bucket_id = 'manager-profile-images');

drop policy if exists "profile_images_insert_own" on storage.objects;
create policy "profile_images_insert_own"
on storage.objects
for insert
to authenticated
with check (
  bucket_id = 'manager-profile-images'
  and auth.uid()::text = (storage.foldername(name))[1]
);

drop policy if exists "profile_images_update_own" on storage.objects;
create policy "profile_images_update_own"
on storage.objects
for update
to authenticated
using (
  bucket_id = 'manager-profile-images'
  and auth.uid()::text = (storage.foldername(name))[1]
)
with check (
  bucket_id = 'manager-profile-images'
  and auth.uid()::text = (storage.foldername(name))[1]
);

create or replace function public.claim_manager_login_key(
  p_login_key text,
  p_profile_image_url text,
  p_phone text default null
)
returns public.manager_profiles
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
  v_email text := auth.email();
  v_key_row public.manager_login_keys;
  v_profile public.manager_profiles;
begin
  if v_user_id is null then
    raise exception 'You must be logged in to claim a login key';
  end if;

  select *
  into v_key_row
  from public.manager_login_keys
  where login_key = p_login_key
    and is_active = true
    and used_by is null
  for update;

  if not found then
    raise exception 'Invalid or already used login key';
  end if;

  if lower(v_key_row.email) <> lower(v_email) then
    raise exception 'This login key does not belong to your email';
  end if;

  insert into public.manager_profiles (
    user_id, email, full_name, member_id, phone, profile_image_url
  ) values (
    v_user_id,
    v_email,
    v_key_row.full_name,
    v_key_row.member_id,
    coalesce(p_phone, v_key_row.phone),
    p_profile_image_url
  )
  on conflict (user_id) do update
    set phone = excluded.phone,
        profile_image_url = excluded.profile_image_url,
        updated_at = now()
  returning * into v_profile;

  update public.manager_login_keys
  set used_by = v_user_id,
      used_at = now()
  where login_key = v_key_row.login_key;

  return v_profile;
end;
$$;

grant execute on function public.claim_manager_login_key(text, text, text) to authenticated;

insert into public.manager_login_keys (login_key, email, member_id, full_name, phone)
values
  ('ARRYA-001-KEY', 'arrya.manager@example.com', 'ARRYA-001', 'Arrya Manager', '+919900000001'),
  ('MGR-002-KEY', 'member2@example.com', 'MGR-002', 'Manager Two', '+919900000002')
on conflict (login_key) do nothing;
