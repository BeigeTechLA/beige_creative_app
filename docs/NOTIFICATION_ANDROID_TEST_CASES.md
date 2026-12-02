# Android push notification test cases

Date: 2026-11-30. Scope: CP dev flavor (`com.app.cpbeige.dev`).
Related implementation: [notification redirect parity](NOTIFICATION_REDIRECT_PARITY_PLAN.md).

## Execution plan

| Phase | Goal | Files Touched | Done Criteria | Status |
|-------|------|---------------|---------------|--------|
| 1 | Inspect notification paths and emulator | Existing service/router/tests | Gaps identified, emulator connected | Completed |
| 2 | Add unit, widget and integration coverage | `test/core/notifications/`, `integration_test/notification_routing_test.dart`, service injection constructor | Deterministic coverage for payloads, launch sources and redirection | Completed |
| 3 | Verify and record | This checklist, phase task, migration log | Host and Android results recorded; real-delivery gaps explicit | Completed |

## Automated coverage

Regression found during Android log review: `type=profile` matched the file-event
substring first. Profile/account classification now precedes file classification;
unit, service and router assertions cover the correction.

- Payload unit tests: topic precedence, chat/booking identifier aliases, numeric IDs, nested data, empty aliases, casing, notification versus data title/body, malformed nested data, unknown types and raw-map copying.
- Service tests: normal launch, terminated FCM launch, terminated local notification launch, persisted-tap recovery/clearing, FCM launch precedence, malformed persisted/local payloads, background-open callback, foreground channels, tap-only navigation, persistence callback and initialize-once behavior.
- Widget tests: all destination types, missing/invalid IDs, query/path/extra identity, already-open target, changed conversation, splash/auth/connectivity/account gates, retry, rejected navigation, errors, detach/reattach and latest pending tap wins.
- Five service-to-screen widget journeys: foreground local tap, background FCM open, terminated FCM capture, terminated local capture and persisted tap. Each waits behind a readiness gate, reaches a visible conversation and verifies Back has no duplicate destination.
- Android integration entry runs the router and service suites with `IntegrationTestWidgetsFlutterBinding`. Production service/parser/tap-router/GoRouter execute; Firebase, local notifications and preferences are controlled test doubles. Destination screens are small harness widgets, not authenticated feature screens.

These tests do **not** prove network FCM delivery, background-isolate startup, native tray rendering, OS permission handling, actual process death, backend entity authorization or the production router's provider wiring. Run the manual cases below on the normal dev app for those boundaries.

## Reproduce automated tests

```sh
flutter test --no-pub test/core/notifications
flutter analyze --no-pub lib/core/notifications test/core/notifications integration_test/notification_routing_test.dart
JAVA_HOME=/Users/krunaldoshi/Library/Java/JavaVirtualMachines/jbr-21.0.11/Contents/Home flutter test --no-pub integration_test/notification_routing_test.dart --flavor dev --dart-define-from-file=env/dev.json -d emulator-5554
```

## Manual preparation

1. Run the ordinary app (the integration entry point is a harness):
   `flutter run --flavor dev -t lib/main_dev.dart --dart-define-from-file=env/dev.json -d emulator-5554`.
2. Use a Google Play/Google APIs emulator, network access, an active approved test account, and allowed notification permission. Record Android API, app build and account state.
3. Use the current emulator registration token privately in the dev Firebase project/backend sender. Use valid chat, booking and folder IDs belonging to that test account. Never commit tokens or sender credentials.
4. Send each fixture twice: notification+data, then high-priority data-only. Use a unique title per case and record send time, arrival time, tap time, screenshot and resulting destination. Sending a notification without routing data can only exercise fallback behavior.
5. Foreground = app visible. Background = Home button with app process alive. Terminated = background process removed, verified by absence of PID. Removing Recents alone does not prove process death. Settings Force stop is a separate case, not a substitute for ordinary termination.

Example HTTP v1 message body (send through your authorized sender):

```json
{
  "message": {
    "token": "CURRENT_EMULATOR_TOKEN",
    "notification": {"title": "QA-FG-CHAT-001", "body": "Open the test conversation"},
    "android": {"priority": "HIGH"},
    "data": {"type": "chat", "chat_id": "VALID_CHAT_ID", "title": "QA-FG-CHAT-001", "body": "Open the test conversation"}
  }
}
```

For data-only, omit `notification`. FCM data values must be strings. Nested-object parsing is unit-tested; do not put objects directly into HTTP v1 `data`.

## Redirection fixtures

Execute each row in foreground, warm background and terminated state, for both payload forms (6 combinations per row).

| ID | Data fields | Expected destination |
|----|-------------|----------------------|
| R01 | `type=chat`, `chat_id=<valid>` | That conversation; query and extra preserve its ID |
| R02 | `type=chat`, no ID | Messages list |
| R03 | `type=booking`, `booking_id=<valid integer>` | Upcoming shoot details for that project |
| R04 | `type=booking`, missing ID | Shoots list |
| R05 | `type=booking`, `booking_id=invalid` | Shoots list, no crash |
| R06 | `type=meeting`, `meeting_id=<valid>` | Meetings route with meetingId query; verify actual screen behavior |
| R07 | `type=meeting`, only valid `booking_id` | Related shoot details |
| R08 | `type=meeting`, no IDs | Meetings list |
| R09 | `type=files`, `folder_id=<valid>` | File folder route for supplied ID |
| R10 | `type=files`, no IDs | Files root |
| R11 | `type=profile` | My Profile |
| R12 | `type=deeplink`, `route=/messages` | Internal Messages route |
| R13 | `type=deeplink`, external HTTPS or `//host` route | Notifications list; no external navigation |
| R14 | Unrecognized type, no identifying fields | Notifications list |

Do not infer that a meeting is selected or a file preview opens merely because the correct route query/path is present. Confirm actual feature UI with valid backend records.

## Manual Test Summary

All manual cases are **Not run** until a real push sender is available and evidence is recorded.

| # | Step | Expected Result | Edge Cases |
|---|------|-----------------|------------|
| M01 | Foreground; deliver notification+data; do not tap | One local notification, current screen unchanged | Correct title/body/icon/channel |
| M02 | Foreground; deliver data-only, then tap | One local notification; correct R01–R14 destination | No premature routing |
| M03 | Home button; deliver notification+data; tap tray | App resumes to target, no duplicate local alert | Check process remained alive |
| M04 | Home button; deliver data-only; tap tray | Background handler displays local alert; target opens | Correct channel and sound settings |
| M05 | Remove background process; deliver notification+data; tap | Cold-start capture survives splash and reaches target | Verify PID absent before delivery |
| M06 | Remove background process; deliver data-only; tap | Local notification launches app and restores target | Exercises native launch-details path |
| M07 | Receive while backgrounded, remove process, wait 2+ minutes, tap | Existing tray item still opens intended target | Repeat both payload forms |
| M08 | Kill first; receive; wait 2+ minutes; tap | Delayed cold-start tap reaches target | No automatic dismissal or routing loss |
| M09 | Open same target, receive and tap | No duplicate route; Back behaves normally | Same versus different conversation IDs |
| M10 | Receive two distinct notifications; tap each | Each opens its corresponding entity | Avoid title/ID collisions |
| M11 | Tap while offline; reconnect | Pending target opens once when ready | Cold and warm app |
| M12 | Tap while logged out; sign in | Login guard respected, then target opens | Valid same-account entity |
| M13 | Tap as guest/pending/rejected/incomplete account | Protected screen stays guarded | Verify active-account transition later |
| M14 | Rapid repeat tap/resume/readiness callbacks | No duplicate navigation or retry loop | Back stack remains usable |
| M15 | Receive notification, dismiss without tapping | No navigation | Relaunch via app icon |
| M16 | Deny Android notification permission | No visible alert; no crash or unsolicited redirect | Re-enable permission and resend |
| M17 | Disable one notification channel | Disabled category is silent/hidden per OS settings | Other channels still work |
| M18 | Lock emulator, deliver, unlock and tap | Correct target after unlock | Lock-screen privacy settings |
| M19 | Force stop via Settings; send; manually reopen; resend | Record stopped-app delivery separately; verify recovery after reopen | Do not count this as M05/M06 |
| M20 | Tap deleted/unauthorized entity | Controlled error/empty UI; no crash or unauthorized data | Chat, shoot and folder |
| M21 | Tap unknown internal path | No crash; record router error and pending-state behavior | Current router retains rejected targets; no endless frame loop |
| M22 | Logout then login to another account, tap old tray entry | No prior-account data exposure | Requires real backend authorization |
| M23 | Logout, send to old token; login again and send current token | Token teardown/registration behaves correctly | Backend token removal and refresh |
| M24 | Reboot emulator; open app once; send again | Notification registration and channels work | Record current token; do not assume unchanged |

## Results

- Host notification suite: **80/80 passed**.
- First Android router-only run: **24/24 passed** on `emulator-5554` (`sdk_gphone64_arm64`). Runner emitted `adb uninstall ... com.app.cpbeige` / `DELETE_FAILED_INTERNAL_ERROR` during cleanup; test assertions passed. Dev flavor package is `com.app.cpbeige.dev`.
- Final expanded Android run: **49/49 passed**, Android API 34, `emulator-5554`, dev flavor. No cleanup failure in the final run.
- Scoped static analysis: **No issues found**. `git diff --check`: passed.
- Logs: `/tmp/cp-notification-tests.log`, `/tmp/cp-notification-android-final.log`, `/tmp/cp-notification-analysis.log`. Full unrelated project suite was not rerun.
- Live FCM and all M/R native-delivery combinations: **Not run**. Requires an authorized sender and authenticated normal app.
