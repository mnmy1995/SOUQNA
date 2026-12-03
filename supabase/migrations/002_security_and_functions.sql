create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path=public as $$
 select exists(select 1 from public.admin_users where user_id=auth.uid())
$$;
create or replace function public.is_manager()
returns boolean language sql stable security definer set search_path=public as $$
 select exists(select 1 from public.admin_users where user_id=auth.uid() and role in ('manager','super_admin'))
$$;

create or replace function public.on_auth_user_created()
returns trigger language plpgsql security definer set search_path=public as $$
begin
 insert into public.profiles(id,phone) values(new.id,new.phone) on conflict(id) do nothing;
 return new;
end $$;
drop trigger if exists auth_user_profile on auth.users;
create trigger auth_user_profile after insert on auth.users for each row execute function public.on_auth_user_created();

create or replace function public.get_or_create_conversation(p_ad_id uuid,p_seller_id uuid)
returns uuid language plpgsql security invoker set search_path=public as $$
declare v_id uuid; v_buyer uuid := auth.uid();
begin
 if v_buyer is null or v_buyer=p_seller_id then raise exception 'Invalid participants'; end if;
 if not exists(select 1 from public.ads where id=p_ad_id and seller_id=p_seller_id and status='active') then
   raise exception 'Ad is not available';
 end if;
 if exists(select 1 from public.user_blocks where (blocker_id=v_buyer and blocked_id=p_seller_id) or (blocker_id=p_seller_id and blocked_id=v_buyer)) then
   raise exception 'Conversation is blocked';
 end if;
 insert into public.conversations(ad_id,buyer_id,seller_id) values(p_ad_id,v_buyer,p_seller_id)
 on conflict(ad_id,buyer_id,seller_id) do update set ad_id=excluded.ad_id returning id into v_id;
 return v_id;
end $$;
grant execute on function public.get_or_create_conversation(uuid,uuid) to authenticated;

alter table public.profiles enable row level security;
alter table public.governorates enable row level security;
alter table public.districts enable row level security;
alter table public.areas enable row level security;
alter table public.categories enable row level security;
alter table public.ads enable row level security;
alter table public.ad_images enable row level security;
alter table public.favorites enable row level security;
alter table public.conversations enable row level security;
alter table public.messages enable row level security;
alter table public.user_blocks enable row level security;
alter table public.reports enable row level security;
alter table public.notifications enable row level security;
alter table public.admin_users enable row level security;
alter table public.audit_logs enable row level security;

create policy "read active governorates" on public.governorates for select to anon,authenticated using(is_active);
create policy "read active districts" on public.districts for select to anon,authenticated using(is_active);
create policy "read active areas" on public.areas for select to anon,authenticated using(is_active);
create policy "read active categories" on public.categories for select to anon,authenticated using(is_active);
create policy "profile own select" on public.profiles for select to authenticated using(id=auth.uid() or public.is_admin());
create policy "profile own update" on public.profiles for update to authenticated using(id=auth.uid()) with check(id=auth.uid());
create policy "ads public active or own" on public.ads for select to anon,authenticated using(status='active' or seller_id=auth.uid() or public.is_admin());
create policy "ads own insert" on public.ads for insert to authenticated with check(seller_id=auth.uid() and status in ('draft','pending'));
create policy "ads own update" on public.ads for update to authenticated using(seller_id=auth.uid()) with check(seller_id=auth.uid() and status in ('draft','pending','sold','hidden'));
create policy "ads admin update" on public.ads for update to authenticated using(public.is_admin()) with check(public.is_admin());
create policy "images read active ad" on public.ad_images for select to anon,authenticated using(exists(select 1 from public.ads a where a.id=ad_id and (a.status='active' or a.seller_id=auth.uid() or public.is_admin())));
create policy "images owner manage" on public.ad_images for all to authenticated using(exists(select 1 from public.ads a where a.id=ad_id and a.seller_id=auth.uid())) with check(exists(select 1 from public.ads a where a.id=ad_id and a.seller_id=auth.uid()));
create policy "favorites own" on public.favorites for all to authenticated using(user_id=auth.uid()) with check(user_id=auth.uid());
create policy "conversation participant read" on public.conversations for select to authenticated using(auth.uid() in (buyer_id,seller_id));
create policy "conversation buyer create" on public.conversations for insert to authenticated with check(buyer_id=auth.uid());
create policy "messages participant read" on public.messages for select to authenticated using(exists(select 1 from public.conversations c where c.id=conversation_id and auth.uid() in(c.buyer_id,c.seller_id)));
create policy "messages participant send" on public.messages for insert to authenticated with check(sender_id=auth.uid() and exists(select 1 from public.conversations c where c.id=conversation_id and auth.uid() in(c.buyer_id,c.seller_id)));
create policy "blocks own" on public.user_blocks for all to authenticated using(blocker_id=auth.uid()) with check(blocker_id=auth.uid());
create policy "reports own insert" on public.reports for insert to authenticated with check(reporter_id=auth.uid());
create policy "reports reporter or admin read" on public.reports for select to authenticated using(reporter_id=auth.uid() or public.is_admin());
create policy "reports admin update" on public.reports for update to authenticated using(public.is_admin()) with check(public.is_admin());
create policy "notifications own" on public.notifications for select to authenticated using(user_id=auth.uid());
create policy "notifications own update" on public.notifications for update to authenticated using(user_id=auth.uid()) with check(user_id=auth.uid());
create policy "admin own read" on public.admin_users for select to authenticated using(user_id=auth.uid() or public.is_manager());
create policy "audit manager read" on public.audit_logs for select to authenticated using(public.is_manager());

-- Realtime publication for chat. Ignore if already added.
do $$ begin alter publication supabase_realtime add table public.messages; exception when duplicate_object then null; when undefined_object then null; end $$;

-- Initial categories
insert into public.categories(name_ar,slug,sort_order) values
('منتجات وسلع','goods',1),('سيارات ومركبات','vehicles',2),('عقارات وأراضٍ','real-estate',3),
('خدمات','services',4),('إلكترونيات','electronics',5),('أثاث ومفروشات','furniture',6)
on conflict(slug) do nothing;
