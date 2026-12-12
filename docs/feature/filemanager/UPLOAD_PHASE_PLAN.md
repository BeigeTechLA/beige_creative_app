# CP App Mobile Upload — Phase-wise Implementation Plan (Android + iOS)

> Source brief: `Beige_CP_Upload_Plan.md` (same folder).
> **Confirmed web flow + backend asks: `WEB_UPLOAD_FLOW.md` (same folder) — share that with backend.**
> Rules file: `FLUTTER_UPLOAD_CONSTRAINTS.md` (its S3/multipart assumptions are superseded by §1.2 below).
> Tracks FM8 tasks 8.01, 8.03–8.08 in `FILE_MANAGER_API_PLAN.md` §10.
> Status: **Draft v2 — 2026-12-11.** Phase 1a–2 unblocked; Phase 3–4 blocked on backend ask B1.
>
> **Scope:** File Manager upload only (`lib/features/file_manager/`).
> **Out of scope — do not touch:** profile / signup uploads (`FormData` via
> `auth_repository_impl.dart`, `profile_repository_impl.dart`,
> `profile_files_repository_impl.dart`). They are a separate feature and
> stay unchanged.

---

## 1. Where things stand

### 1.1 App today

| Area | Current state | File |
|---|---|---|
| Entry | Folder screen → Upload → `FmUploadSheet` → `UploadNotifier.startUpload` | `presentation/screens/folder_contents_screen.dart:421`, `presentation/widgets/fm_upload_sheet.dart:252` |
| Picker | `image_picker.pickMultipleMedia` (photos + video) + `file_picker` (docs). MIME allowlist. | `fm_upload_sheet.dart` |
| Limits | 5 GB total / 50 files per batch, Wi-Fi warning > 50 MB | `fm_upload_sheet.dart:52-72` |
| Permission call | `POST upload-policies/batch` — no `conflictMode`, exact `fileSize`, all files in one call | `data/sources/upload_remote_source.dart:43`, `domain/models/fm_upload_item.dart` |
| Response parsing | Reads `item.uploadUrl` / `item.headers` → **empty URL** against real backend | `data/dtos/fm_upload_policy_dto.dart` |
| Storage upload | **Raw `PUT`** of file stream → **wrong method** for a POST policy | `upload_remote_source.dart:58-85` |
| Confirm | `POST files-uploaded/batch` with client-built path, no `userId`/`authorName`/`userEmail` | `upload_remote_source.dart:88-97` |
| State | Global `NotifierProvider` (not auto-dispose). Sequential, no retry, no persistence. Cancel only closes sheet (upload keeps running). `reset()` never called. | `presentation/providers/upload_notifier.dart`, `upload_state.dart` |
| Android | No foreground-service / notification permissions. `READ_MEDIA_IMAGES` intentionally removed (commit `16f8789`). | `android/app/src/main/AndroidManifest.xml` |
| iOS | Target 15.0. No background-session handling. | `ios/Runner/AppDelegate.swift`, `Info.plist` |

**Conclusion: the app's current upload cannot succeed against the backend.** Phase 1a fixes this.

### 1.2 Backend today (confirmed by live capture — details in `WEB_UPLOAD_FLOW.md`)

```
1. POST upload-conflicts            → exists? + resolvedFilepath
2. POST upload-policies/batch (≤50) → per file data.url + data.fields (GCS V4 POST policy) | skipped
3. POST https://storage.googleapis.com/beigestorage1/  (multipart/form-data: fields…, file last) → 201
4. POST files-uploaded/batch (≤100) + userId/authorName/userEmail → created
```

- Storage = **Google Cloud Storage**, bucket `beigestorage1`. Not S3.
- One request per file. **No chunked / resumable upload API exists.**
- Website: 3 parallel uploads, 3 tries (0.8 s / 1.6 s backoff), `fileSize + 1 MB` in step 2, real size in step 4.

---

## 2. Open Questions

### 2.1 Backend (full wording + status tracked in `BACKEND_OPEN_QUESTIONS.md`)

| # | Ask | Blocks |
|---|---|---|
| B1 | New endpoint returning a **GCS resumable session URI** per file | Phase 3, 4 |
| B2 | `files-uploaded/batch` unchanged after resumable upload | Phase 3 |
| B3 | Cancel semantics for resumable sessions | Phase 3 |
| B4 | POST policy validity window | Phase 2 |
| B5 | Server max file / batch size; purpose of `+1 MB` | Phase 1 |
| B6 | One client notification per `files-uploaded/batch` call? | Phase 1 done-criteria |
| B7 | `replace` = overwrite or new version? | Phase 1 copy |
| B8 | CP app token works on upload endpoints as-is; rate limits? | Phase 1 |

### 2.2 Product / mobile (answer in planning)

| # | Question | Default if no answer |
|---|---|---|
| P1 | Per-phase caps: constraints doc says 5 GB / 50 files per batch; brief says 10 photos → 100 photos → 5 GB video → 50 GB. Which wins? | Brief's per-phase caps; update constraints doc |
| P2 | Android: stay Photo Picker + Files (SAF) only, no `READ_MEDIA_*`? | Yes |
| P3 | iOS force-quit kills uploads. UX = banner on reopen + local notification "Open BEIGE to continue"? | Yes |
| P4 | iOS USB files above N GB → send to web uploader. N? | 10 GB |
| P5 | Phase 1 replaces `UploadNotifier` (only used by `FmUploadSheet` + 1 test), or keep it alongside? | Replace |
| P6 | Before B1 lands, allow videos via POST policy (no resume) up to a small cap, e.g. 500 MB? | Yes, 500 MB |

---

## 3. Shared Architecture

One Dart codebase, two native setups. Two transports behind one interface:

| Transport | Backend calls | Use for | Phase |
|---|---|---|---|
| **POST policy** (exists) | steps 1–4 above | photos, docs, small videos | 1a–2 |
| **GCS resumable** (needs B1) | conflicts → `upload-sessions/batch` → chunked `PUT` to `sessionUri` with `Content-Range` → `files-uploaded/batch` | large video, USB, anything that must resume | 3–4 |

```
lib/features/file_manager/
  data/upload/
    upload_api.dart               // conflicts, policies, (sessions), confirm — DTOs match WEB_UPLOAD_FLOW.md
    upload_queue_db.dart          // sqflite: sessions, files, chunks (Phase 2+)
    transport.dart                // interface
    transport_post_policy.dart    // multipart/form-data POST to data.url
    transport_resumable.dart      // GCS resumable chunk PUT + status query (Phase 3)
    chunk_slicer.dart             // isolate: range → temp chunk file (iOS background)
    source_reader.dart            // file path | Android content:// | iOS bookmark (Phase 4)
    disk_space.dart               // MethodChannel
  domain/models/upload_batch.dart, upload_file.dart
  presentation/providers/upload_queue_notifier.dart
  presentation/widgets/fm_upload_status_bar.dart     // persistent bar (FM8.08)
```

Rules for every phase:
- File bytes go client → GCS. API only signs and registers.
- Each file independent: one failure never blocks others.
- Confirm uses the **server-returned** path (`resolvedFilepath` / `data.filepath`).
- Confirm sends `userId`, `authorName`, `userEmail` from `SessionStore` (drives "author" in listings).
- Batch: ≤ 50 files per policy call, ≤ 100 per confirm call. Upload concurrency 3.
- Retry with backoff; failed files listed individually with Retry.
- No on-device compression of originals. Thumbnails stay server-side.
- File reads never on UI isolate; never load whole file in memory.

GCS resumable notes (Phase 3+):
- Chunk size must be a multiple of 256 KiB. Default **8 MiB**; adaptive up to 64 MiB for huge files.
- Resume = `PUT sessionUri` with `Content-Range: bytes */<total>` → `308` + `Range: bytes=0-N` → continue at N+1.
- Session URI valid 7 days; no per-chunk signing; survives app restart.
- Cancel = `DELETE sessionUri` (or B3 endpoint). GCS drops abandoned sessions after 7 days.

Packages:

| Package | Use | Phase |
|---|---|---|
| `dio` (present) | Foreground POST-policy upload (`FormData`, fields then `file`) | 1a |
| `background_downloader` | Background uploads. Multipart form upload with `fields` (POST policy) and binary `PUT` (resumable chunks). iOS background `URLSession`, Android WorkManager + foreground mode | 2 |
| `sqflite` | Queue persistence (repo has no codegen) | 2 |
| `connectivity_plus` (present) | Pause on loss, resume on reconnect, Wi-Fi-only | 2–3 |
| `flutter_local_notifications` (optional) | iOS "uploads paused" / done | 2 |
| In-repo native plugin | Android SAF range reads + UIDT job, iOS bookmarks, disk space | 4 |

---

## 4. Platform Considerations

| Concern | Android | iOS |
|---|---|---|
| Picking photos/videos | System Photo Picker via `image_picker`. No `READ_MEDIA_*`. Returns a **cached copy** (extra storage). | `PHPicker` via `image_picker`. Returns copy in tmp. iCloud-only originals download first ("Preparing…"). Verify no HEIC/ProRes transcoding. |
| Picking USB / files | SAF → `content://`. `file_picker` copies to cache → not OK for huge files → native picker in Phase 4. `takePersistableUriPermission` for resume after restart. | `UIDocumentPicker` → security-scoped URL; access ends on release/unplug. Keep bookmark data. |
| Background | WorkManager job ~10 min cap → foreground mode with notification. | Background `URLSession`, out-of-process, **file-on-disk uploads only**. Dart not running while suspended. |
| POST policy in background | Worker streams form body. | Multipart form body must be a file on disk → `background_downloader` builds it → **temporary extra copy of each file**. Verify in Phase 0 spike. |
| Resumable in background | Worker reads byte range directly. | Each chunk = temp file on disk; enqueue a window of chunks ahead; top up when app wakes. |
| Long-running limits | Android 14+: FGS type `dataSync` + `FOREGROUND_SERVICE_DATA_SYNC`. **Android 15+: `dataSync` capped at 6 h / 24 h** → User-Initiated Data Transfer job (`RUN_USER_INITIATED_JOBS`, API 34+) in Phase 4. | OS may defer on low power / cellular. **Force-quit kills all tasks** (no workaround). |
| Notifications | Android 13+ `POST_NOTIFICATIONS`; progress notification required for FGS. | Local notification permission for alerts. |
| Disk space | `StatFs`. | `volumeAvailableCapacityForImportantUsageKey` → privacy manifest reason `E174.1`. |
| Store review | Play Console FGS `dataSync` declaration + demo video. | None for background URLSession. |

---

## 5. Phase Plan

| Phase | Goal | Files Touched | Done Criteria | Status |
|-------|------|---------------|---------------|--------|
| 0 | Backend contract + spike. Send `WEB_UPLOAD_FLOW.md` to backend; get B1–B7 answered. Spike `background_downloader` multipart-form POST to GCS policy (Android + iOS, backgrounded) and binary `PUT` to a test resumable session. | `docs/feature/filemanager/*` only (spike on throwaway branch) | B4–B7 answered; B1 agreed with ETA; spike proves POST-policy upload works backgrounded on both platforms and measures iOS temp-copy overhead | Not Started |
| 1a | **Fix today's upload to match the web flow** (foreground, Dio) | `fm_upload_policy_dto.dart` (parse `data.url`/`data.fields`/`skipped`/`resolvedFilepath`), `fm_upload_item.dart` (+`conflictMode`, +1 MB in policy request), `upload_remote_source.dart` (form POST, fields then `file`, expect 201; confirm adds `userId`/`authorName`/`userEmail`), `upload_repository*.dart`, `upload_notifier.dart` (use server path), tests | 1 photo uploaded from app appears in folder with correct author; matches web request shapes in `WEB_UPLOAD_FLOW.md` | Not Started |
| 1 | **Foreground parity with web**: duplicate check + Replace/Skip, 3 parallel, 3 tries with backoff, batching 50/100, real cancel, Retry-failed, caps (≤ 10 photos, ≤ 50 MB each — P1) | new `upload_queue_notifier.dart` (replaces `UploadNotifier` — P5), `data/upload/{upload_api,transport,transport_post_policy}.dart`, `fm_upload_sheet.dart` (conflict prompt, retry, cancel), tests | 10 photos upload on Android + iOS device; duplicate prompt works; airplane-mode mid-upload → only failed files retry; cancel stops requests; client sees delivery in User app (B6) | Not Started |
| 2 | **Background + persistent queue** (POST policy via `background_downloader`), ~100 photos | `pubspec.yaml` (+`background_downloader`, `sqflite`, notifications), `upload_queue_db.dart`, `transport_post_policy.dart` (background), `upload_queue_notifier.dart` (`rehydrate()`), `fm_upload_status_bar.dart` + shell mount, `lib/app/start_app.dart`; **Android** `AndroidManifest.xml`; **iOS** `AppDelegate.swift` | 100 photos complete with app backgrounded on both platforms; reopen after OS-kill resumes queue (unfinished files restart, finished not repeated); iOS force-quit shows clear message | Not Started |
| 3 | **Video with resumable uploads** (needs B1–B3): chunked GCS resumable, Wi-Fi-only toggle, free-space check, auto pause/resume. Caps 2–5 GB. Before B1: videos ≤ 500 MB via POST policy (P6). | `upload_api.dart` (+sessions), `transport_resumable.dart`, `chunk_slicer.dart`, `disk_space.dart` + channel, `fm_upload_sheet.dart` (video, Wi-Fi toggle), DB chunk table | 5 GB video survives airplane-mode toggles + backgrounding and resumes from last confirmed byte, not zero; Wi-Fi-only respected; low space blocked before copy | Not Started |
| 4 | **Large files + USB** (25 GB batches, ~50 GB video). Android streams from USB, no copy; iOS copies chunks within temp access or redirects to web | new `packages/beige_upload_native/` (Kotlin SAF + range reader + UIDT job; Swift document picker + bookmarks + chunk copy), `source_reader.dart`, adaptive chunk size, unplug handling, raised caps | 25 GB/100-photo USB batch completes on Android; 50 GB USB video uploads on Android without phone storage growth; unplug → "Source missing", resumes on re-plug; iOS shows web redirect above P4 | Not Started |
| 5 | **Hardening + release** | `test/features/file_manager/upload/*`, `integration_test/upload_flow_test.dart`, `PrivacyInfo.xcprivacy`, `MIGRATION_LOG.md`, `AI_HANDOFF.md`, `FILE_MANAGER_API_PLAN.md` FM8 rows, Play Console form | Unit tests (DTOs, state machine, retry, rehydrate, chunk math); analyze clean; store forms submitted | Not Started |

---

## 6. Phase Details

### Phase 0 — Backend contract + spike
1. Share `WEB_UPLOAD_FLOW.md` with backend. Agree B1 request/response shape and ETA.
2. Spike (throwaway branch):
   - `background_downloader` `UploadTask` multipart form: `url` = `data.url`, `fields` = `data.fields`, file field name `file`, expect `201`. Run backgrounded on Android + iOS device.
   - Measure iOS temp body file (size, location, cleanup).
   - Binary `PUT` with `Content-Range` to a manually created GCS resumable session (backend can give one test URI).
3. Decide caps (P1) and update `FLUTTER_UPLOAD_CONSTRAINTS.md` (GCS, POST policy, resumable).

### Phase 1a — Fix today's upload
- `FmUploadPolicyDto`: read `items[].data.url`, `items[].data.fields` (map), `items[].skipped` / `data.skipped`, `resolvedFilepath` / `data.filepath`.
- `FmUploadItem.toPresignJson()`: add `conflictMode` (default `skip`), send `fileSize + 1048576`.
- `UploadRemoteSource.uploadToStorage`: `FormData` with every `fields` entry in order, then `MultipartFile.fromFile(path)` as `file`; `POST data.url`; no Beige auth header; success = 201/204.
- `confirmUploads`: body `{items, userId, authorName, userEmail}`; item `filepath` = server path; real `fileSize`.
- Keep sequential + foreground for this step. Small, testable PR.

### Phase 1 — Foreground parity with web
- `UploadQueueNotifier`: batch → files with status `queued | uploading | uploaded | skipped | failed`.
- Flow: conflicts → prompt Replace/Skip for `exists` → policies (chunks of 50) → upload (3 parallel, 3 tries 0.8/1.6 s) → confirm (chunks of 100, 3 tries) → refresh folder.
- Cancel: `CancelToken` on all in-flight requests; queued → back to queued; sheet shows "Upload cancelled. Uploaded X/N".
- Retry failed: re-runs only failed files (fresh policy).
- Caps per P1; validate before any network call.
- Android/iOS: no native changes. Photo Picker / PHPicker copies cleaned after upload.

### Phase 2 — Background + persistent queue
Shared:
- `sqflite` tables `upload_batches`, `upload_files` (+ `upload_chunks` in Phase 3).
- Policy fetched **just before** enqueue (B4); on `403` re-fetch once.
- Task id `"$batchId:$fileId"`; group = batch id; listener writes status to DB, triggers confirm when batch files are terminal.
- `rehydrate()` on start: reconcile DB with `FileDownloader` task records; re-enqueue unfinished files (POST policy restarts the file from zero — acceptable for photos).
- Persistent `FmUploadStatusBar` in shell.

Android:
- Manifest: `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_DATA_SYNC`, `POST_NOTIFICATIONS`; WorkManager `SystemForegroundService` with `foregroundServiceType="dataSync"` (`tools:node="merge"`).
- `FileDownloader().configure(androidConfig: [(Config.runInForeground, Config.always)])` + progress notification.
- Request `POST_NOTIFICATIONS` before first upload.

iOS:
- `AppDelegate.swift`: forward `handleEventsForBackgroundURLSession` if `background_downloader` doesn't auto-register.
- Move picked media from tmp to `Application Support/uploads/`.
- Free-space check covers file + temp multipart body (spike result).
- Force-quit detection on launch → banner "Uploads stopped because the app was closed. Tap Resume."

### Phase 3 — Video, resumable (needs B1–B3)
- `upload-sessions/batch` → `sessionUri` per file, stored in DB.
- Chunks 8 MiB (multiple of 256 KiB). After each chunk store confirmed offset (`308` + `Range`).
- Resume / reconnect: status query `Content-Range: bytes */total` → continue from returned offset.
- iOS: sliding window of chunk files on disk (e.g. 8 × 8 MiB), delete after confirm.
- Wi-Fi-only (default on > 50 MB): `requiresWiFi` + `connectivity_plus` gate.
- Connectivity loss → `paused`; reconnect → resume automatically.
- Confirm via `files-uploaded/batch` unchanged (B2). Cancel via `DELETE sessionUri` / B3.
- Before B1 lands: videos ≤ 500 MB via POST policy (P6), no resume.

### Phase 4 — Large files + USB
- Adaptive chunk: `clamp(roundUp256KiB(size / 9000), 8 MiB, 64 MiB)`.
- `SourceReader`: file / Android `content://` / iOS bookmark.
- Unplug: read error → file `paused (source missing)`, keep offset, resume on re-plug.
- Android native: SAF picker, `takePersistableUriPermission`, range read via `openFileDescriptor` + channel position, upload in **UIDT job** (API 34+) or FGS `dataSync` (≤ 13), stream each chunk from USB to `sessionUri` — no copy.
- iOS native: document picker (`asCopy: false`) + bookmark; copy chunks (not whole file) while app is awake inside security scope; above P4 → web-uploader message.

### Phase 5 — Hardening + release
- Tests: DTO parsing against captured JSON in `WEB_UPLOAD_FLOW.md`, state machine, retry/backoff, rehydrate, chunk math.
- Android: Play Console FGS declaration; verify no `READ_MEDIA_*` in merged manifest.
- iOS: `PrivacyInfo.xcprivacy` disk-space reason `E174.1`.
- Docs: FM8 rows, `MIGRATION_LOG.md`, `AI_HANDOFF.md`.

---

## 7. Risks

| Risk | Impact | Mitigation |
|---|---|---|
| B1 delayed | No resumable → large video unreliable | Phase 1a–2 ship first; P6 small-video cap meanwhile |
| iOS background multipart needs temp copy | Doubles storage per file | Spike in Phase 0; free-space check; resumable chunks in Phase 3 avoid it |
| POST policy expires before background start | `403` | Fetch just-in-time; re-fetch on `403` (B4) |
| iOS suspended app can't enqueue more chunks | Slow background progress | Chunk window ahead; top-up on wake; honest UI copy |
| Android 15 `dataSync` 6 h cap | 50 GB upload killed | UIDT job in Phase 4 |
| Picker copies double storage | Large video fails on full phone | Free-space check; SAF/native range reads |
| OEM battery killers | Background stops | Foreground mode + resume on reopen; device test matrix |

---

## 8. Manual Test Summary

| # | Step | Expected Result | Edge Cases |
|---|------|-----------------|------------|
| 1 | P1a: Upload 1 photo to Post-Production/Raw Footage from app | File appears in folder (app + web) with uploader as author | Path with `#` and spaces |
| 2 | P1: Upload a photo whose name already exists | Replace/Skip prompt; Skip → "Skipped"; Replace → file replaced | Two selected files with same name |
| 3 | P1: Pick 10 photos (≤ 50 MB), upload | 3 at a time, per-file progress, all complete, one delivery + one notification to client (B6) | 11th photo / 60 MB photo blocked before any network call |
| 4 | P1: Airplane mode mid-upload, then off, tap Retry failed | Only failed files re-upload | Policy expired → re-fetched |
| 5 | P1: Cancel mid-upload | All requests stop; no partial file in folder; sheet shows uploaded X/N | Cancel during confirm |
| 6 | P2: Queue 100 photos, background app 10 min | Uploads continue; Android shows progress notification | Notification permission denied (Android 13+) |
| 7 | P2: Android swipe-away mid-batch, reopen | Continues in foreground service or resumes on reopen; finished files not re-uploaded | Low-RAM device; OEM battery saver |
| 8 | P2: iOS force-quit mid-batch, reopen | Banner explains stop; Resume finishes remaining files | Phone reboot mid-upload |
| 9 | P3: 5 GB video on Wi-Fi, toggle Wi-Fi off/on twice | Auto-pause, auto-resume from last confirmed byte | Wi-Fi-only on + cellular only → stays paused |
| 10 | P3: 5 GB video with 3 GB free | Blocked before copy with clear message | Space drops during upload |
| 11 | P3: iOS iCloud-only video | "Preparing…" then original-quality upload | Cancel during preparation |
| 12 | P4 Android: USB-C drive, 100 photos / 25 GB | Completes; phone free space ~unchanged | exFAT vs FAT32 |
| 13 | P4 Android: 50 GB USB video, > 6 h | Continues via UIDT job | Android 13 device (FGS path) |
| 14 | P4: Unplug USB mid-upload, re-plug | "Source missing", then resumes from last offset | Different drive / renamed file |
| 15 | P4 iOS: 20 GB file from USB | Web-uploader message (above P4) | Below threshold → chunk copy + upload while app open |
| 16 | All: Two batches to different folders | Separate deliveries and notifications | Same file name in both |
