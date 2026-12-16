# Design System — KeepVault

## Surface Mode & Direction

KeepVault is an **Operate** mobile application (Android Material 3 & iOS adaptive) built as a security-first fork of Google Keep.

- **Familiarity first:** Retains Keep's instant-capture muscle memory (floating search pill, masonry/list toggle, pinned vs. others hierarchy, color-tinted cards, bottom capture bar + FAB, navigation drawer).
- **Signature move — Vault Seal & Redacted Veil:**
  - A one-tap Vault Seal shield button inside the floating search pill triggers immediate biometric lock with haptic confirmation.
  - Locked notes remain visibly categorized by their tint, title, and labels, while concealing sensitive text/checklist lines behind geometric redaction bars and a `"Toque para desbloquear"` fingerprint cue until biometrically verified.

## Palette & Surfaces

Both Light and Dark themes are first-class appearances. All foreground/surface pairs maintain ≥ 4.5:1 contrast.

| Role | Light | Dark | Usage |
|---|---|---|---|
| Canvas | `#F7F5F0` | `#131417` | Warm archival paper / deep slate-obsidian background |
| Elevated Card | `#FFFFFF` | `#1C1E23` | Default note surface and grouped settings cards |
| Tinted Shell | `#EFECE5` | `#24272E` | Floating search pill, bottom capture bar, inputs |
| Structural Outline | `#DED9CE` | `#333742` | 1px hairline card/input borders (single elevation strategy) |
| Primary Ink | `#1B1A17` | `#F3F1EC` | Headings, note body, primary labels |
| Secondary Ink | `#5B574E` | `#A8A49B` | Timestamps, muted hints, completed checklist items |
| Vault Accent (Primary) | `#A86F0C` | `#E6B84F` | FAB, Vault Seal, active lock pills, primary CTAs |
| Vault Accent Container | `#F6E7C8` | `#3E3016` | Selected drawer items, emblem fill, avatar badge |

### Curated Note Tints (10 keys)

Defined in [keep_colors.dart](lib/core/theme/keep_colors.dart): `default`, `coral`, `peach`, `sand`, `mint`, `sage`, `fog`, `storm`, `dusk`, `blossom`. Each tint ships paired `lightFill`/`lightBorder` and `darkFill`/`darkBorder` values calibrated to preserve text legibility in both themes.

## Typography & Density

- Native platform sans stack (Roboto on Android, SF Pro on iOS) mapped exclusively through Material 3 text roles (`headlineSmall`, `titleLarge`, `titleMedium`, `titleSmall`, `bodyLarge`, `bodyMedium`, `labelLarge`, `labelSmall`).
- Tabular numerals (`FontFeature.tabularFigures()`) applied to edit timestamps, checklist counters, and vault badges.
- Responsive staggered masonry grid: 2 columns on compact phones (`< 640dp`), 3 columns on medium screens (`>= 640dp`), 4 columns on expanded tablets (`>= 960dp`), with a 1-column list toggle persisted in secure preferences.
- Card border radius: `14dp`; pill search bar: `28dp`; FAB: `16dp`.

## Native Platform Ergonomics

- **Touch targets:** `MaterialTapTargetSize.padded` (minimum 48×48 dp on Android / 44×44 pt on iOS).
- **Adaptive controls:** `SwitchListTile.adaptive`, `AlertDialog.adaptive`, `RefreshIndicator.adaptive`, `CircularProgressIndicator.adaptive`, predictive back transitions on Android, and native Cupertino edge-swipe back transitions on iOS.
- **Privacy protection:** Android `FLAG_SECURE` via `io.keepvault/privacy` MethodChannel plus a Flutter `PrivacyCurtainOverlay` during `inactive`/`paused` lifecycle states.
