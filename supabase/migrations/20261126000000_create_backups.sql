-- Snapshot backup keuangan per akun.
-- Jalankan file ini di Supabase SQL Editor sebelum memakai sinkronisasi cloud.

create table if not exists public.backups (
  user_id uuid primary key references auth.users(id) on delete cascade,
  payload jsonb not null,
  updated_at timestamptz not null default now(),
  transaction_count integer not null default 0,
  category_count integer not null default 0,
  size_bytes integer not null default 0,
  schema_version integer not null default 2
);

alter table public.backups enable row level security;

-- Aplikasi memakai publishable/anon key. Hanya pengguna yang sudah login yang
-- boleh mengakses tabel; anon tidak mendapatkan hak apa pun.
revoke all on table public.backups from anon, authenticated;
grant select, insert, update, delete on table public.backups to authenticated;

drop policy if exists "backups_select_own" on public.backups;
create policy "backups_select_own"
on public.backups
for select
to authenticated
using ((select auth.uid()) = user_id);

drop policy if exists "backups_insert_own" on public.backups;
create policy "backups_insert_own"
on public.backups
for insert
to authenticated
with check ((select auth.uid()) = user_id);

drop policy if exists "backups_update_own" on public.backups;
create policy "backups_update_own"
on public.backups
for update
to authenticated
using ((select auth.uid()) = user_id)
with check ((select auth.uid()) = user_id);

drop policy if exists "backups_delete_own" on public.backups;
create policy "backups_delete_own"
on public.backups
for delete
to authenticated
using ((select auth.uid()) = user_id);

comment on table public.backups is
  'Snapshot JSON keuangan per pengguna; akses dibatasi RLS ke auth.uid() = user_id.';
