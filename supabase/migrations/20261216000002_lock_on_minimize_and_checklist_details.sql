-- KeepVault migration 2:
-- 1. Add optional rich details text column to checklist items.
-- 2. Default biometric auto-lock timeout to 0 (always lock when app is minimized).

alter table public.note_checklist_items
  add column if not exists details text not null default '';

alter table public.user_security_preferences
  alter column lock_timeout_seconds set default 0;

-- Migrate existing accounts from the previous 30s default to immediate lock on minimize.
update public.user_security_preferences
set lock_timeout_seconds = 0
where lock_timeout_seconds = 30;
