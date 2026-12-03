create extension if not exists pgcrypto;
do $$ begin
 create type public.ad_status as enum ('draft','pending','active','rejected','sold','hidden','removed');
exception when duplicate_object then null; end $$;
do $$ begin
 create type public.item_condition as enum ('new','used','unspecified');
exception when duplicate_object then null; end $$;

create table if not exists public.governorates(
 id bigint generated always as identity primary key, name_ar text not null unique, is_active boolean not null default true);
create table if not exists public.districts(
 id bigint generated always as identity primary key, governorate_id bigint not null references public.governorates(id),
 name_ar text not null, is_active boolean not null default true, unique(governorate_id,name_ar));
create table if not exists public.areas(
 id bigint generated always as identity primary key, district_id bigint not null references public.districts(id),
 name_ar text not null, is_active boolean not null default true, unique(district_id,name_ar));

create table if not exists public.profiles(
 id uuid primary key references auth.users(id) on delete cascade,
 display_name text not null default '', phone text, avatar_path text, bio text,
 governorate_id bigint references public.governorates(id),
 district_id bigint references public.districts(id), area_id bigint references public.areas(id),
 account_status text not null default 'active' check(account_status in ('active','suspended','deleted')),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now());

create table if not exists public.categories(
 id bigint generated always as identity primary key, parent_id bigint references public.categories(id),
 name_ar text not null, slug text not null unique, icon text, sort_order int not null default 0, is_active boolean not null default true);
create table if not exists public.ads(
 id uuid primary key default gen_random_uuid(), seller_id uuid not null references public.profiles(id),
 category_id bigint not null references public.categories(id),
 governorate_id bigint references public.governorates(id), district_id bigint references public.districts(id), area_id bigint references public.areas(id),
 title text not null check(char_length(title) between 5 and 120),
 description text not null check(char_length(description) between 10 and 10000),
 price numeric(14,2) check(price is null or price>=0), currency text not null default 'IQD',
 negotiable boolean not null default false, condition public.item_condition not null default 'unspecified',
 status public.ad_status not null default 'pending', views_count bigint not null default 0,
 moderation_reason text, moderated_by uuid references public.profiles(id), moderated_at timestamptz,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create table if not exists public.ad_images(
 id uuid primary key default gen_random_uuid(), ad_id uuid not null references public.ads(id) on delete cascade,
 storage_path text not null unique, display_order int not null default 0, created_at timestamptz not null default now());
create table if not exists public.favorites(
 user_id uuid not null references public.profiles(id) on delete cascade,
 ad_id uuid not null references public.ads(id) on delete cascade, created_at timestamptz not null default now(),
 primary key(user_id,ad_id));
create table if not exists public.conversations(
 id uuid primary key default gen_random_uuid(), ad_id uuid references public.ads(id) on delete set null,
 buyer_id uuid not null references public.profiles(id), seller_id uuid not null references public.profiles(id),
 created_at timestamptz not null default now(), check(buyer_id<>seller_id), unique(ad_id,buyer_id,seller_id));
create table if not exists public.messages(
 id uuid primary key default gen_random_uuid(), conversation_id uuid not null references public.conversations(id) on delete cascade,
 sender_id uuid not null references public.profiles(id), body text not null check(char_length(body) between 1 and 4000),
 sent_at timestamptz not null default now());
create table if not exists public.user_blocks(
 blocker_id uuid not null references public.profiles(id) on delete cascade,
 blocked_id uuid not null references public.profiles(id) on delete cascade,
 created_at timestamptz not null default now(), primary key(blocker_id,blocked_id), check(blocker_id<>blocked_id));
create table if not exists public.reports(
 id uuid primary key default gen_random_uuid(), reporter_id uuid not null references public.profiles(id),
 ad_id uuid references public.ads(id), reported_user_id uuid references public.profiles(id),
 reason text not null, details text, status text not null default 'open' check(status in ('open','reviewing','resolved','dismissed')),
 created_at timestamptz not null default now());
create table if not exists public.notifications(
 id uuid primary key default gen_random_uuid(), user_id uuid not null references public.profiles(id) on delete cascade,
 title text not null, body text not null default '', read_at timestamptz, created_at timestamptz not null default now());
create table if not exists public.admin_users(
 user_id uuid primary key references public.profiles(id) on delete cascade,
 role text not null check(role in ('moderator','manager','super_admin')));
create table if not exists public.audit_logs(
 id bigint generated always as identity primary key, actor_id uuid references public.profiles(id),
 action text not null, target_type text not null, target_id text, metadata jsonb not null default '{}',
 created_at timestamptz not null default now());

create index if not exists ads_feed_idx on public.ads(status,created_at desc);
create index if not exists ads_category_idx on public.ads(category_id,status,created_at desc);
create index if not exists messages_conv_idx on public.messages(conversation_id,sent_at);
