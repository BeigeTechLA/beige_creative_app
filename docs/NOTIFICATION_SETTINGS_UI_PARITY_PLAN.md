# Notification Settings UI Parity Plan (CP ← Client)

**Created:** 2026-12-02
**Status:** Awaiting review — no code changed yet
**Reference app:** `biegeapp` (client) — treated as the source of truth
**Target app:** `biegeCPapp` (creative)

## Files compared

| App | Screen | Bottom sheet |
|---|---|---|
| Client | `biegeapp/lib/features/profile/presentation/screens/notification_settings_screen.dart` | `biegeapp/lib/features/profile/presentation/widgets/notification_categories_bottom_sheet.dart` |
| CP | `lib/features/profile/presentation/screens/notification_settings_screen.dart` | `lib/features/profile/presentation/widgets/notification_category_sheet.dart` |

CP state lives in `lib/features/profile/presentation/providers/notification_settings_providers.dart`.

---

## Gap list

### A. Notification Settings screen — visual

| # | Area | Client | CP |
|---|---|---|---|
| 1 | Page title | `titleSmall`, 22 / w700 | `bodyMedium`, 16 / w600 (much smaller) |
| 2 | Push row icon | 48×48 rounded (14) box, `notifBlueBg` background, `Icons.smartphone_rounded` in `notifBlue` | 40×40 SVG `AppAssets.icPushNotification` |
| 3 | Row title weight | w600 | w500 |
| 4 | Toggle size | default `AppToggleSwitch` | 41×26 |
| 5 | Email Notifications row | shown (`notifPurpleBg` box, `mail_outline_rounded`) | **commented out** |
| 6 | Smart Delivery info card | shown (`notifInfoBg`, title `notifInfoTitle`, body `notifInfoBody`) | **commented out** |
| 7 | Future Ready section + 2 cards (AI Summaries, Workflow Automation) | shown | **commented out** |
| 8 | Spacing after push row | `AppSpacing.md` (12) | 16 |
| 9 | Loading overlay | `AppLoadingOverlay` while loading or saving | none — screen shows default values until data loads |
| 10 | Back icon | tinted `AppColors.white` | untinted SVG |

### B. Notification Settings screen — behaviour (bugs in CP)

| # | Client | CP |
|---|---|---|
| 11 | Turning push **off** saves to the server right away; the category sheet opens only when turning **on** | Sheet opens on both on and off; turning off is **not saved** unless Save is pressed in the sheet |
| 12 | Row tap does nothing while push is off | Row tap always opens the sheet |
| 13 | Save waits for the server, then shows a success or error snackbar | `savePushPreferences()` is not awaited → success sheet shows even if the save fails |

### C. Category bottom sheet — visual

| # | Area | Client | CP |
|---|---|---|---|
| 14 | Background / top radius | `surfaceInput`, 28 | `surfaceVariant`, 24 |
| 15 | Drag handle | 36 wide, `white60` | 40 wide, `white30` |
| 16 | Category icons | 44×44 box (`surfaceVariant`, radius 12) + white material icon | 40×40 SVG assets |
| 17 | Gap between rows | always `AppSpacing.md` (12) | **none between Shoots and Payments**, 16 between the rest |
| 18 | Save button | 52 high, radius `AppRadii.massive`, `primary` / `onPrimary`, w700 16 | `AppCtaButton` |
| 19 | Divider | `AppColors.dividerDark` | `AppColors.white10` |
| 20 | Bottom padding | respects `viewInsets` + safe-area padding | fixed 12 |

### D. Tokens missing in CP

Client `lib/app/colors.dart` defines these; CP does not:

| Token | Value |
|---|---|
| `notifBlueBg` | `0xFFEBF3FF` |
| `notifBlue` | `0xFF2563EB` |
| `notifPurpleBg` | `0xFFF3E8FF` |
| `notifPurple` | `0xFF9333EA` |
| `notifInfoBg` | `0xFFEFF6FF` |
| `notifInfoTitle` | `0xFF1E40AF` |
| `notifInfoBody` | `0xFF1E3A8A` |

CP has similar but different tokens (`blueSkyWash`, `blueElectric`, `purpleWash`, `magentaAccent`), which the commented-out CP code uses.

---

## Phase plan

| Phase | Goal | Files Touched | Done Criteria | Status |
|-------|------|---------------|---------------|--------|
| 1 | Screen look parity (#1–4, 8–10): title, push icon box, text weights, spacing, back tint, loading overlay | `notification_settings_screen.dart`, `lib/app/colors.dart` (add `notif*` tokens) | Side-by-side screenshots match client | Not Started |
| 2 | Behaviour fix (#11–13): save immediately on push off; open sheet only on push on; disable row tap while off; await save before showing success or error | `notification_settings_screen.dart`, `notification_category_sheet.dart`, `notification_settings_providers.dart` (`savePushPreferences` / `saveEmailPreferences` return a success/failure result) | Push-off survives an app restart; a failed save shows an error, not success | Not Started |
| 3 | Restore Email row, Smart Delivery card, Future Ready section (#5–7) — **depends on Q1** | `notification_settings_screen.dart` | Sections show and match client | Not Started |
| 4 | Bottom sheet look parity (#14–20) | `notification_category_sheet.dart` | Sheet matches client | Not Started |
| 5 | Verify: `flutter analyze`, update widget/golden tests, log the change | `test/**/notification*`, `MIGRATION_LOG.md`, `docs/AI_HANDOFF.md` if needed | analyze 0 issues, tests green | Not Started |

---

## Open questions (answer before coding)

1. **Email row, Smart Delivery, Future Ready** — these were commented out in CP on purpose. Is that because the backend doesn't support email preferences for creatives yet? Options: bring all three back / bring back only Smart Delivery + Future Ready / keep all hidden.
2. **Icons** — CP uses its own SVG files (`notifications_phone.svg`, `notificationCategory*` icons). Switch to the client's material icons in coloured boxes for an exact match, or keep the SVGs and only fix size and spacing?
3. **Save button** — keep `AppCtaButton` (CP's shared button) or copy the client's `ElevatedButton` style exactly?
4. **Success feedback** — CP shows `NotificationSuccessSheet`; the client shows a snackbar. Keep CP's success sheet but show it only after the save actually succeeds, or switch to the snackbar?

### Decisions

| Q | Answer | Date |
|---|---|---|
| 1 | _pending_ | |
| 2 | _pending_ | |
| 3 | _pending_ | |
| 4 | _pending_ | |

---

## Manual Test Summary

| # | Step | Expected Result | Edge Cases |
|---|------|-----------------|------------|
| 1 | Open Profile → Notification Settings | Layout matches client; loading overlay shows, then saved values appear | Slow network; offline |
| 2 | Turn push OFF | Saved right away, no sheet opens; row tap disabled | Restart app → still OFF |
| 3 | Turn push ON | Saved, then category sheet opens | Close sheet without saving → categories unchanged |
| 4 | Change categories, press Save | Success shown only after server confirms | Server error → error shown, not success |
| 5 | Turn every category off, press Save | Push switch flips OFF automatically (existing CP rule) | Turn one back on → push flips ON |
| 6 | Email row (if restored) | Same flow as push | Backend doesn't support email yet |
| 7 | Compare bottom sheet side by side with client | Spacing, icons, button match | Small phone: list scrolls, Save stays visible |
