# Product

<!-- impeccable:product-schema 1 -->

## Platform

adaptive

## Stack

Flutter (Android & iOS adaptive UI) + Supabase (Auth, PostgreSQL with Row Level Security, Realtime sync) + `local_auth` (device fingerprint / Face ID / device credential fallback) + `flutter_secure_storage`.

## Users

Individuals who rely on quick-capture notes and checklists throughout the day (personal reminders, ideas, shopping lists, private credentials, sensitive drafts) and want the speed and familiarity of Google Keep combined with device-native biometric protection and private cloud sync.

## Product Purpose

KeepVault is a security-first fork of Google Keep for mobile. It enables instant capture and organization of text notes and checklists—with color coding, pinning, labels, search, archive, and trash—while protecting the workspace and individual sensitive notes behind Supabase Authentication and device biometrics (fingerprint / Face ID).

## Positioning

Unlike standard note apps that open directly to exposed content or require slow manual master-password entry every time, KeepVault pairs Google Keep's frictionless capture and visual card layout with layered biometric protection: Supabase-authenticated cloud sync, automatic app lock on launch/resume, privacy screen masking in the OS app switcher, and per-note vault locking that blurs/redacts sensitive notes inside the main grid until biometrically verified.

## Operating Context

- Daily mobile use across bright outdoor and dim indoor lighting (first-class Light and Dark themes).
- One-handed quick capture via bottom action bar and FAB; frequent switching between notes, checklists, search, and labels.
- Re-entry from background requires fast fingerprint/biometric unlock (with configurable auto-lock grace period and device PIN/pattern fallback).
- Offline-resilient interaction with optimistic local updates synchronized to Supabase PostgreSQL.

## Capabilities and Constraints

- **Authentication:** Supabase Auth email/password sign-up, sign-in, sign-out, password recovery, and persisted session management.
- **Biometric Protection:** Device fingerprint / Face ID via `local_auth` with fallback to device credentials; configurable global app lock on launch/resume, auto-lock timeout, and manual quick-lock trigger.
- **Per-Note Vault Lock:** Any note can be toggled as "Locked" (`is_locked`); locked notes conceal their body/checklist preview in the list/grid and require biometric verification before opening or editing.
- **Keep Core Features:** Text notes, interactive checklists (add, toggle, reorder, remove items, convert between text and checklist), curated note color tints, pin/unpin, custom labels (create, rename, delete, assign to notes), instant full-text search (title, body, checklist items, label filters, color filters), archive/unarchive, trash with restore and permanent delete.
- **Adaptive Native Experience:** Respects Android Material 3 and iOS Human Interface Guidelines conventions (adaptive switches, dialogs, bottom sheets, safe areas, minimum 48dp/44pt touch targets, dynamic text scaling, Reduce Motion).
- **Database Security:** Supabase PostgreSQL schema with strict Row Level Security (`auth.uid() = user_id`) on `notes`, `note_checklist_items`, `labels`, `note_labels`, and `user_security_preferences`.
- **Undecided / Out of MVP Scope:** Image attachments / Supabase Storage media, voice recordings, collaborative sharing, and Google/Apple OAuth providers (deferred from MVP).

## Brand Commitments

- Name: **KeepVault**
- Tone: Direct, calm, trustworthy, zero hype; UI copy in Portuguese (PT-BR) by default, clear and concise.

## Evidence on Hand

- Greenfield repository on branch `main`.
- No existing Supabase project credentials committed; app loads `SUPABASE_URL` and `SUPABASE_ANON_KEY` via `--dart-define` / `.env` configuration with clear setup documentation and a local demo/preview fallback mode notice when unconfigured so the app never crashes silently.

## Product Principles

1. **Speed without exposing privacy:** Opening a note or capturing a thought should feel as fast as Google Keep once unlocked, while sensitive notes stay redacted until explicitly verified.
2. **Earned familiarity over novelty:** Retain Keep's proven mental model (masonry/list toggle, pinned section, color-coded cards, instant search, drawer destinations) so users never have to relearn note-taking.
3. **Defense in depth by default:** Combine Supabase Row Level Security, secure local storage, app-level biometric lock, and per-note vault locks seamlessly.
4. **Native ergonomics on both platforms:** Follow Material 3 and iOS HIG expectations for navigation, feedback, touch targets, and Light/Dark contrast.
