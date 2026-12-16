-- KeepVault initial PostgreSQL schema for Supabase
-- Includes notes, checklist items, labels, note-label joins, security preferences,
-- triggers, indexes, Realtime publication, and strict Row Level Security (RLS).

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------------
-- 1. Tables
-- ---------------------------------------------------------------------------

create table if not exists public.notes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  title text not null default '',
  content text not null default '',
  note_type text not null default 'text' check (note_type in ('text', 'checklist')),
  color_key text not null default 'default' check (
    color_key in (
      'default', 'coral', 'peach', 'sand', 'mint',
      'sage', 'fog', 'storm', 'dusk', 'blossom'
    )
  ),
  is_pinned boolean not null default false,
  is_archived boolean not null default false,
  is_trashed boolean not null default false,
  is_locked boolean not null default false,
  trashed_at timestamptz,
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now())
);

create table if not exists public.note_checklist_items (
  id uuid primary key default gen_random_uuid(),
  note_id uuid not null references public.notes(id) on delete cascade,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  text text not null default '',
  is_checked boolean not null default false,
  position integer not null default 0,
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now())
);

create table if not exists public.labels (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name text not null check (char_length(trim(name)) between 1 and 50),
  created_at timestamptz not null default timezone('utc', now())
);

create table if not exists public.note_labels (
  note_id uuid not null references public.notes(id) on delete cascade,
  label_id uuid not null references public.labels(id) on delete cascade,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  created_at timestamptz not null default timezone('utc', now()),
  primary key (note_id, label_id)
);

create table if not exists public.user_security_preferences (
  user_id uuid primary key default auth.uid() references auth.users(id) on delete cascade,
  biometric_lock_enabled boolean not null default true,
  lock_timeout_seconds integer not null default 30 check (lock_timeout_seconds in (0, 30, 60, 300)),
  hide_in_app_switcher boolean not null default true,
  allow_device_credential_fallback boolean not null default true,
  updated_at timestamptz not null default timezone('utc', now())
);

-- ---------------------------------------------------------------------------
-- 2. Indexes
-- ---------------------------------------------------------------------------

create index if not exists idx_notes_user_listing
  on public.notes (user_id, is_trashed, is_archived, is_pinned desc, updated_at desc);

create index if not exists idx_notes_user_locked
  on public.notes (user_id, is_locked)
  where is_locked = true;

create index if not exists idx_checklist_note_position
  on public.note_checklist_items (note_id, position asc);

create unique index if not exists idx_labels_user_name_ci
  on public.labels (user_id, lower(trim(name)));

create index if not exists idx_note_labels_label
  on public.note_labels (label_id);

-- ---------------------------------------------------------------------------
-- 3. Triggers
-- ---------------------------------------------------------------------------

create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = timezone('utc', now());
  return new;
end;
$$;

drop trigger if exists trg_notes_updated_at on public.notes;
create trigger trg_notes_updated_at
  before update on public.notes
  for each row execute function public.set_updated_at();

drop trigger if exists trg_checklist_updated_at on public.note_checklist_items;
create trigger trg_checklist_updated_at
  before update on public.note_checklist_items
  for each row execute function public.set_updated_at();

drop trigger if exists trg_security_prefs_updated_at on public.user_security_preferences;
create trigger trg_security_prefs_updated_at
  before update on public.user_security_preferences
  for each row execute function public.set_updated_at();

-- Auto-create default security preferences for new Supabase Auth users
create or replace function public.handle_new_user_security_prefs()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.user_security_preferences (user_id)
  values (new.id)
  on conflict (user_id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created_security_prefs on auth.users;
create trigger on_auth_user_created_security_prefs
  after insert on auth.users
  for each row execute function public.handle_new_user_security_prefs();

-- ---------------------------------------------------------------------------
-- 4. Row Level Security (RLS)
-- ---------------------------------------------------------------------------

alter table public.notes enable row level security;
alter table public.note_checklist_items enable row level security;
alter table public.labels enable row level security;
alter table public.note_labels enable row level security;
alter table public.user_security_preferences enable row level security;

-- notes policies
create policy "Users can view their own notes"
  on public.notes for select
  using (auth.uid() = user_id);

create policy "Users can insert their own notes"
  on public.notes for insert
  with check (auth.uid() = user_id);

create policy "Users can update their own notes"
  on public.notes for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

create policy "Users can delete their own notes"
  on public.notes for delete
  using (auth.uid() = user_id);

-- note_checklist_items policies (verify ownership of parent note)
create policy "Users can view checklist items of their own notes"
  on public.note_checklist_items for select
  using (auth.uid() = user_id);

create policy "Users can insert checklist items into their own notes"
  on public.note_checklist_items for insert
  with check (
    auth.uid() = user_id
    and exists (
      select 1 from public.notes n
      where n.id = note_id and n.user_id = auth.uid()
    )
  );

create policy "Users can update their own checklist items"
  on public.note_checklist_items for update
  using (auth.uid() = user_id)
  with check (
    auth.uid() = user_id
    and exists (
      select 1 from public.notes n
      where n.id = note_id and n.user_id = auth.uid()
    )
  );

create policy "Users can delete their own checklist items"
  on public.note_checklist_items for delete
  using (auth.uid() = user_id);

-- labels policies
create policy "Users can view their own labels"
  on public.labels for select
  using (auth.uid() = user_id);

create policy "Users can insert their own labels"
  on public.labels for insert
  with check (auth.uid() = user_id);

create policy "Users can update their own labels"
  on public.labels for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

create policy "Users can delete their own labels"
  on public.labels for delete
  using (auth.uid() = user_id);

-- note_labels policies (verify ownership of both note and label)
create policy "Users can view their own note-label links"
  on public.note_labels for select
  using (auth.uid() = user_id);

create policy "Users can attach their own labels to their own notes"
  on public.note_labels for insert
  with check (
    auth.uid() = user_id
    and exists (
      select 1 from public.notes n
      where n.id = note_id and n.user_id = auth.uid()
    )
    and exists (
      select 1 from public.labels l
      where l.id = label_id and l.user_id = auth.uid()
    )
  );

create policy "Users can remove their own note-label links"
  on public.note_labels for delete
  using (auth.uid() = user_id);

-- user_security_preferences policies
create policy "Users can view their own security preferences"
  on public.user_security_preferences for select
  using (auth.uid() = user_id);

create policy "Users can insert their own security preferences"
  on public.user_security_preferences for insert
  with check (auth.uid() = user_id);

create policy "Users can update their own security preferences"
  on public.user_security_preferences for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- ---------------------------------------------------------------------------
-- 5. Helper RPC for emptying trash safely
-- ---------------------------------------------------------------------------

create or replace function public.empty_trash()
returns integer
language plpgsql
security invoker
as $$
declare
  deleted_count integer;
begin
  delete from public.notes
  where user_id = auth.uid()
    and is_trashed = true;
  get diagnostics deleted_count = row_count;
  return deleted_count;
end;
$$;

-- ---------------------------------------------------------------------------
-- 6. Enable Supabase Realtime
-- ---------------------------------------------------------------------------

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.notes;
    alter publication supabase_realtime add table public.note_checklist_items;
    alter publication supabase_realtime add table public.labels;
    alter publication supabase_realtime add table public.note_labels;
  end if;
exception
  when duplicate_object then null;
end;
$$;
