-- Хүснэгтүүдэд шууд хандах эрхийг зөвхөн admin_users жагсаалтад байгаа хүнд өгнө.
--
-- Өмнө нь water_bills дээр "to authenticated using (true)" бодлого байсан.
-- Supabase-д бүртгэл (signup) анхнаасаа нээлттэй тул publishable key-тэй хэн ч
-- supa.auth.signUp() хийгээд нэвтэрч, бүх айлын мэдээллийг уншиж, paid = true
-- болгож, дүнг өөрчилж чадах байсан.
--
-- Айлууд (index.html) зөвхөн list_months / get_bills / get_bill RPC-ээр
-- (security definer) уншина — эдгээрт энэ өөрчлөлт нөлөөлөхгүй.
-- Edge Function-ууд service_role ашигладаг тул RLS-д хамаарахгүй.
--
-- !!! Энэ migration-ий дараа admin-ыг жагсаалтад нэмэх хэрэгтэй (SQL Editor):
--   insert into public.admin_users (user_id)
--   select id from auth.users where email = 'АДМИНЫ_EMAIL';

create table if not exists public.admin_users (
  user_id uuid primary key references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.admin_users enable row level security;
-- Бодлого байхгүй = browser-оос хэн ч уншиж/өөрчилж чадахгүй.
revoke all on public.admin_users from anon, authenticated;

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from public.admin_users where user_id = auth.uid());
$$;
revoke all on function public.is_admin() from public, anon;
grant execute on function public.is_admin() to authenticated;

-- ── water_bills ─────────────────────────────────────────────────────────
alter table public.water_bills enable row level security;

drop policy if exists "public read"   on public.water_bills;
drop policy if exists "public write"  on public.water_bills;
drop policy if exists "public update" on public.water_bills;
drop policy if exists "admin read"    on public.water_bills;
drop policy if exists "admin write"   on public.water_bills;
drop policy if exists "admin update"  on public.water_bills;

create policy "admin read" on public.water_bills
  for select to authenticated using (public.is_admin());
create policy "admin write" on public.water_bills
  for insert to authenticated with check (public.is_admin());
create policy "admin update" on public.water_bills
  for update to authenticated using (public.is_admin()) with check (public.is_admin());

-- Нэвтрээгүй хүнд хүснэгтийн эрх огт хэрэггүй (RPC-ээр уншина).
revoke all on public.water_bills from anon;

-- ── qpay_invoices ───────────────────────────────────────────────────────
-- Зөвхөн Edge Function (service_role) ашиглана.
do $$
begin
  if to_regclass('public.qpay_invoices') is not null then
    execute 'alter table public.qpay_invoices enable row level security';
    execute 'revoke all on public.qpay_invoices from anon, authenticated';
  end if;
end $$;

-- ── Хуучин хүснэгтүүд (toot_tolbor, toot_zadargaa) ───────────────────────
-- Одоогийн хуудсууд эдгээрийг ашигладаггүй ч регистр, утас зэрэг хувийн
-- мэдээлэлтэй, нийтэд нээлттэй уншиж/бичиж болох байсан. Нээлттэй бодлогыг устгана.
do $$
declare t text;
begin
  foreach t in array array['toot_tolbor', 'toot_zadargaa'] loop
    if to_regclass('public.' || t) is not null then
      execute format('alter table public.%I enable row level security', t);
      execute format('drop policy if exists "public read" on public.%I', t);
      execute format('drop policy if exists "public write" on public.%I', t);
      execute format('drop policy if exists "public update" on public.%I', t);
      execute format('revoke all on public.%I from anon, authenticated', t);
    end if;
  end loop;
end $$;
