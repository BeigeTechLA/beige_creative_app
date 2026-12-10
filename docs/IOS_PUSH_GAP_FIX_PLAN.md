# iOS Push Gap Fix Plan: biegeCPapp (creative)

**Created:** 2026-12-03
**Status:** 2026-12-04: unsafe Phase 2 parts reverted, crash safety kept. Device check pending. Nothing committed.
**Sibling plan:** `biegeapp/docs/pushnotifications/IOS_PUSH_GAP_FIX_PLAN.md`
**Basis:** static review of code and config. Nothing has been built or tested on a device.

## Resume here (updated 2026-12-04)

User decision: revert the unsafe Phase 2 changes, keep crash safety. Done; nothing committed.

Reverted (both apps): `deleteToken()` changes, refresh gate, pending-deletion wait, 5s DELETE cap. Their tests were removed.
The original token gaps and possible logout deadlock remain, to be handled as a separate task with Android retesting.

Kept: `main.dart` guard, init step guards and listener order, one token POST retry (plus same-session check),
`AppDelegate` delegate, pods. Tests: `push_init_guard_test.dart`, `push_token_retry_test.dart`.
Phase 3 tasks 3.2-3.4 affect Android and stay on hold.

Constraint: Android is tested and working and must not break. User's Firebase console is blocked (2-step verification),
so APNs key checks need another project Owner or Editor.
Simulator push check DONE 2026-12-04 (all pass; see `IOS_PUSH_SIM_TEST_REPORT_2026-12-04.md`).
Remaining: real-device push check, badge reset, privacy manifest (beige), entitlements (CP), prod builds, signed IPA check.

## Plan A — iOS-only fixes (approved 2026-12-04, started with A2)

No Dart, Gradle or Android files are touched in this plan.

| Task ID | Description | Files | Status |
|---|---|---|---|
| A2 | CP: align push entitlements with beige. Release-* → `RunnerProd.entitlements` (production), Debug-*/Profile-* → `Runner.entitlements` (development). Changes: Release-dev → production, Profile-prod → development. | `biegeCPapp/ios/Runner.xcodeproj/project.pbxproj` | 🟢 Completed |
| A1 | Both: clear the app icon badge when the app becomes active (`UIScene.didActivateNotification` observer in `AppDelegate`; no new file or plist change). Remove CP's dead `applicationDidBecomeActive` reset. | `ios/Runner/AppDelegate.swift` (both) | 🟢 Completed |
| A3 | Beige: add `PrivacyInfo.xcprivacy` with required-reason APIs UserDefaults `CA92.1` and FileTimestamp `C617.1`; collected-data entries wait for product/legal input. Add to Runner target resources. | `biegeapp/ios/Runner/PrivacyInfo.xcprivacy` (new), `biegeapp/ios/Runner.xcodeproj/project.pbxproj` | 🟢 Completed (API reasons only; collected data pending product/legal) |
| A4 | Both: prod-flavor iOS release build; verify signed app `aps-environment` = production (`codesign -d --entitlements`). Check only, no edits. | none | 🟢 Completed |

Manual test (after A1–A4): install the dev build, send a push, open the app → badge clears; Xcode archive of prod shows push entitlement `production`; App Store Connect upload has no privacy-manifest warning for beige; Android build unchanged (no Android files in diff).

### Earlier notes (2026-12-03, partly superseded)

Nothing is committed. Waiting for the user to choose:

1. **"iOS only" (recommended):** undo all our Dart changes (both apps), do only the Swift and privacy parts of Phase 3, build Android in both apps.
2. **"Undo Phase 2 only":** keep CP's Phase 1 init guards; retest CP Android startup and push taps.
3. **"Fix Phase 2":** keep it, fix the bugs below, fully retest Android logout and push.

User constraint: Android is already tested and working and must not break. Phase 3 was approved before this
constraint; it is on hold and not started. Phase 2 Dart code also runs on Android.

Phase 2 is **not verified**:
- The test run hung for over 6 minutes on the normal (capped) beige code. Cause unknown; prime suspect is the re-entrant
  DELETE test in `test/core/providers/push_session_end_test.dart`. The user declined the kill-and-diagnose command.
- The deadlock fix is unproven. The first version of that test passed even without the cap.
- Last full suites, before that test edit: beige 434 pass / 4 fail, CP 862 pass / 3 fail. No new failing tests versus Phase 1.
- iOS dev debug builds passed after Phase 1 only. No Android build and no device push test has been run.

Open review findings (code reading, not reproduced):
- Both, mainly Android: `deleteToken()` slower than 10s can register a token that then dies.
- The 5s cap does not cancel the DELETE. CP: a late or retried DELETE can remove the same user's new registration.
  Beige: a late expired reply can end a new session.
- CP, pre-existing, high: logging in while logout is finishing can have the new session cleared.
- CP, low: the POST retry should also require the same session id; `initialize()` can still hang launch (no timeout).
- 3.2 notes: decode string `payload`, else `data`; keep CP lookup order.
- 3.3 notes: add `isChatOpen` to the tap router using `router.state`. Do not port beige's check or reuse `matches`.
- 3.4 notes: carry real title/body only; a fallback title would name the chat "Notification".
- 3.2-3.4 all affect Android. Badge fix 3.1 does not.
- Separate existing bug: tapping a push for a list-opened chat pushes a duplicate.
- Expected test failure: `prefills debug login credentials` likely comes from the user's `login_screen.dart` edit.

## Decisions (2026-12-03)

- Permission prompt stays after login. `Podfile.lock` stays committed.
- On 401 session expiry, delete the FCM token on the device.
- Cover all gaps in both apps.
- `device_type` as a header is accepted by the backend. No change.

## Root cause of the critical gap

Under UIScene, plugins register after `didFinishLaunching`. No notification-center delegate is set by then, so
`firebase_messaging` makes itself the delegate. It answers callbacks itself and does not forward them to
`flutter_local_notifications`. Expected effect: foreground banners hidden and local-notification taps lost.

Fix: set `UNUserNotificationCenter.current().delegate = self` in `AppDelegate`. Flutter then fans callbacks out to both
plugins. Do not use `FLTFirebaseMessagingPlugin.configureNotificationCenterDelegate()`: Firebase stays the delegate.

## Plan

| Phase | Goal | Files Touched | Done Criteria | Status |
|---|---|---|---|---|
| 1.1 | Set delegate before `super.application(...)` | `ios/Runner/AppDelegate.swift` | Foreground banner shows and its tap routes | 🟡 In Progress |
| 1.2 | Run `pod install` to completion; commit lock with both notification plugins | `ios/Podfile.lock` | Lock lists `firebase_messaging` and `flutter_local_notifications`; matches `Pods/Manifest.lock`; iOS dev build passes | 🟡 In Progress |
| 1.3 | Guard push init so a failure cannot stop `runApp` | `lib/main.dart` | App renders when push init throws; error reported | 🟡 In Progress |
| 1.4 | Guard each step inside `initialize()`; register FCM listeners first | `lib/core/notifications/push_notification_service.dart` | One failed step does not skip the rest | 🟡 In Progress |
| 2.1 | Delete FCM token on expiry as well as logout | `lib/core/providers/auth_state_provider.dart` | Old token dead after both paths | 🔴 Not Started (reverted) |
| 2.2 | Run `resetToken` even if backend DELETE throws (today a throw skips it); clear cache first; add timeout | `auth_state_provider.dart`, `push_notification_service.dart` | No hang; immediate re-login registers a new token | 🔴 Not Started (reverted) |
| 2.3 | Retry failed token POST once after 3s while still logged in | `lib/core/notifications/push_token_sync_provider.dart` | Transient failure recovers | 🟡 In Progress |
| 3.1 | Replace dead `applicationDidBecomeActive` override with `UIApplication.didBecomeActiveNotification` observer | `ios/Runner/AppDelegate.swift` | Badge is 0 after opening app | 🔴 Not Started |
| 3.2 | Parse JSON-string `payload` and `data` maps | `lib/core/notifications/notification_payload.dart` | Nested string payload routes; malformed JSON is ignored | 🔴 Not Started |
| 3.3 | Suppress foreground banner for the open chat; reuse the tap router's current-route check if suitable | `push_notification_service.dart`, `notification_tap_router.dart` | No banner for open chat; other chats still show | 🔴 Not Started |
| 3.4 | Carry title/body into the local-notification payload | `push_notification_service.dart` | Tap payload keeps title/body | 🔴 Not Started |
| 4.1 | Mask FCM token in debug logs | `push_notification_service.dart` | No full token logged | 🔴 Not Started |
| 4.2 | Align entitlements: Release-dev to production, Profile-prod to development | `ios/Runner.xcodeproj/project.pbxproj` | Debug/Profile development; Release production | 🔴 Not Started |
| 5.1 | Tests for 1.3-3.4 (success, edge, error) | `test/core/notifications/`, `test/core/providers/` | Pass | 🔴 Not Started |
| 5.2 | `make analyze`, `make test`, dev and prod iOS builds | none | No new failures against baseline | 🔴 Not Started |
| 5.3 | Update handoff and migration log; run manual tests | `docs/AI_HANDOFF.md`, `MIGRATION_LOG.md` | All pass | 🔴 Not Started |

Preserve existing uncommitted edits: `login_screen.dart`, `pubspec.yaml`, `docs/NOTIFICATION_SETTINGS_UI_PARITY_PLAN.md`.

## Found in Phase 2

Awaiting the token DELETE during session end could deadlock: a DELETE that returns an expired-session code re-enters
`expireSession()` through the auth interceptor, which waits on the same cleanup. Logout DELETE is now capped at 5s.
Expiry never sends it. Local cleanup does not wait on Firebase; the next token fetch does.

## External checks (user/backend)

| # | Check | Status |
|---|---|---|
| E1 | APNs key uploaded in `beigecp-app` and `beige-cp-app-live` | 🔴 Not Started |
| E2 | Push capability on `com.app.cpbeige.dev` and `com.app.cpbeige` | 🔴 Not Started |
| E3 | Backend uses matching Firebase credentials per environment | 🔴 Not Started |
| E4 | Payload type (alert or data-only). Data-only iOS pushes are throttled and not delivered after a force-quit | 🔴 Not Started |

## Rollback

One commit per phase. Revert that commit.

## Manual Test Summary

| # | State | Steps | Expected |
|---|---|---|---|
| 1 | Foreground | Send alert push | One banner; tap opens target |
| 2 | Foreground | Push for the open chat, then another chat | Only the other chat shows a banner |
| 3 | Background | Tap push | Target opens once |
| 4 | Killed | Tap push | Target opens after splash |
| 5 | Background | Data-only push, tap | Local banner; target opens |
| 6 | Any | Badge push, open app | Badge clears |
| 7 | Logged out | Log out, send to old token | No push |
| 8 | Expired | Force 401, send to old token | No push |
| 9 | Re-login | Log in right after logout | New token registered; push arrives |
| 10 | Token POST | Fail first POST | Retry registers token |
| 11 | Dev + prod | Inspect signed IPA and push via TestFlight | `aps-environment` is production; push arrives |
