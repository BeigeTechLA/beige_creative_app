# iOS Push Notification Simulator Test Report — 2026-12-04

Covers both apps: beige client (`biegeapp`, `com.app.beige.dev`) and Creative Partner (`biegeCPapp`, `com.app.cpbeige.dev`).
The same report is kept in both repos.

## Setup

| Item | Value |
|---|---|
| Simulator | `PushTest`, iPhone, iOS 27.0 (UDID `354D7987-88F9-449D-BDF3-BA1B23776EA5`) |
| Builds | Debug, `dev` flavor, fresh install of both apps (beige branch `notifications`, CP branch `feature_notification`, uncommitted iOS push fixes) |
| Backend | Dev app backend (token registration calls are real) |
| Push method | `xcrun simctl push <udid> <bundle> file.apns` |
| Auth | Logged in by the user; notification permission granted |

Payload used (unique `gcm.message_id` per push so the Firebase plugin handles it):

```json
{
  "gcm.message_id": "r-fg-1",
  "type": "chat",
  "chat_id": "6a980b88f2b74d221a803033",
  "aps": {
    "alert": { "title": "Real FG", "body": "Real chat push" },
    "badge": 1,
    "sound": "default"
  }
}
```

Early runs used a fake `chat_id` (`test-room-1`); final runs used a real chat room (`6a980b88f2b74d221a803033`).

### What this test does and does not prove

- Proves: the iOS notification delegate setup, foreground banners, tap handling and routing in all three app states, payload parsing, and token registration with the backend.
- Does **not** prove: real delivery through FCM → APNs, APNs keys in Firebase, Push capability on the App IDs, or release signing/entitlements. Those need a real device and the Firebase console.

## Results

### Beige client app

| Test | Banner | Tap routes to chat | Evidence |
|---|---|---|---|
| Foreground | ✅ exactly one | ✅ | `foreground_received` → `Foreground local notification displayed` → `Local notification tapped` → `[NotificationTapRouter] destination_reached type=chat`; SpringBoard `willPresentNotification` response 27 (banner+list+sound+badge) |
| Background | ✅ | ✅ | `background_notification_opened` → `destination_reached` |
| Terminated (killed) | ✅ | ✅ (~0.7 s after launch) | `terminated_notification_opened` → `destination_reached`; real room messages loaded |
| Badge clear on open | ❌ stays at 1 | — | Not implemented (expected) |
| FCM token → backend | ✅ | — | `POST push-notifications/tokens 200` |

### CP app

| Test | Banner | Tap routes to chat | Evidence |
|---|---|---|---|
| Foreground | ✅ exactly one | ✅ real messages load | `Foreground notification received` → SpringBoard response 27 → `destination_reached type=chat` |
| Background | ✅ | ✅ real messages load | `Notification opened from background` → `destination_reached` |
| Terminated (killed) | ✅ | ✅ (~4 s after launch, waits for router) | `App launched from terminated state via notification` → `waiting_for_router` → `destination_reached` |
| Badge clear on open | ❌ stays at 1 | — | Not implemented (expected) |
| FCM token → backend | ✅ | — | `POST /push-notifications/tokens 200`, registered for the session |

### Summary

| | Beige | CP |
|---|---|---|
| Foreground banner + tap | ✅ | ✅ |
| Background tap | ✅ | ✅ |
| Killed-app tap | ✅ | ✅ |
| Real chat loads after tap | ✅ | ✅ |
| Badge clears | ❌ | ❌ |
| Token registered | ✅ | ✅ |

The `UNUserNotificationCenter.current().delegate = self` fix in `AppDelegate` works: foreground banners now show and local-notification taps reach Dart in both apps.

## Issues found during testing

| # | Issue | App(s) | Platform impact | Severity |
|---|---|---|---|---|
| T1 | Chat opened from a push shows the **push title** as the chat name in the header (e.g. "Real KILL" instead of the room name); it is not replaced after the room loads. Participant count is correct. | Both | Dart, likely Android too | Medium (UX) |
| T2 | CP logs the **full FCM token** in plain text (`[PushNotificationService] FCM Token: …`). Beige redacts it (`<len:142, suffix:…>`). | CP | Dart, logging only | Medium (security hygiene) |
| T3 | Token `POST push-notifications/tokens` sent **twice** on launch/login (both 200). | Both | Dart, token sync | Low |
| T4 | App icon badge never clears after opening the app or the notification. | Both | iOS only | Low–Medium |

## Notes

- Before the real room id was used, the fake id produced `Cast to ObjectId failed` from the backend — expected, not an app bug.
- `applicationDidBecomeActive` is not called under the UIScene lifecycle, so CP's existing badge reset there is dead code.

## Retest after A1 (badge reset) — 2026-12-04

Fix: `AppDelegate` observes `UIScene.didActivateNotification` and calls `setBadgeCount(0)` (both apps; CP keeps an iOS 15 fallback). CP's dead `applicationDidBecomeActive` override removed.

| Test | Beige | CP |
|---|---|---|
| Push with `badge: 3` while app in background → icon shows 3 | ✅ | ✅ |
| Cold launch → back to Home → badge cleared | ✅ | ✅ |
| Push with `badge: 2` → resume same process (PID unchanged) → badge cleared | ✅ | ✅ |

Issue T4 is fixed.

## A4 — signed IPA push entitlement check — 2026-12-04

`flutter build ipa --release` (App Store export, automatic signing, team GPMQTYN2J7). Checked with `codesign -d --entitlements`.

| Build | Bundle ID | IPA size | Archive (dev-signed) | Exported IPA (distribution) |
|---|---|---|---|---|
| Beige prod | `com.app.beige` | 67.3 MB | development, get-task-allow true | ✅ `aps-environment = production`, get-task-allow false |
| CP prod | `com.app.cpbeige` | 38.1 MB | development, get-task-allow true | ✅ `aps-environment = production`, get-task-allow false |
| CP dev | `com.app.cpbeige.dev` | 38.1 MB | development, get-task-allow true | ✅ `aps-environment = production`, get-task-allow false |

The archive is signed with the development identity, so it shows `development`; the App Store export re-signs it with `production`. This is expected.
Push entitlements being present in the distribution profiles shows the Push Notifications capability is enabled on these 3 App IDs.
Not checked: beige dev (`com.app.beige.dev`) release IPA.
