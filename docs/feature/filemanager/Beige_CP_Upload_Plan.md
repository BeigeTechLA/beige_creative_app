# Beige CP App: Mobile Upload Feature Plan

## 1. Context

**Product:** Beige connects photographers and videographers with clients who book them.

- **CP app** (creative partner app): photographers and videographers use it. Live on the App Store and Play Store.
- **User app:** clients use it. Live on both stores.
- **Tech:** Flutter (Android and iOS), one shared codebase per app.

**Already live:**
- File manager in both apps: viewing and sharing photos and videos.
- Web uploader on the website, using the server's existing **multipart upload API**.

**Missing:** upload of photos and videos from the **CP app** on mobile. Uploaded files go to the client for verification and review, and the client sees them in the User app.

## 2. Real-World Requirements

| Item | Realistic size |
|---|---|
| Single video | Up to ~50 GB |
| Photo batch | ~100 images, ~25 GB total (~250 MB per file) |
| Source | Phone storage, and also USB drives / pen drives attached to the phone |

These sizes are the hard part. At 50 Mbps upload, 50 GB takes over 2 hours; on mobile data it can take most of a day. The phase plan exists so we prove the flow on small files first and scale up step by step.

## 3. Key Decisions (Agreed)

1. **Reuse the existing multipart API** that the website already uses. Do not build a new upload backend.
2. **Use multipart from Phase 1**, even for small photos. Simple single-request uploads would force a rewrite later.
3. **Files go straight to storage**, not through the API server (presigned part URLs, assuming that is how the current multipart API works; confirm).
4. **Limit concurrency, not batch size.** Queue all files, upload 3–4 in parallel.
5. **No on-device compression of originals.** Photographers will notice quality loss. Generate thumbnails and previews on the server.
6. **One "upload session" per delivery.** 100 files show to the client as one delivery, with one notification, not 100.
7. **One Dart codebase, two native setups.** Queue, API calls, progress and UI are shared. Android (foreground service, permissions) and iOS (background URLSession, AppDelegate) need separate platform configuration.

## 4. Platform Constraints

### iOS
- Background uploads only work from a **file on disk**. Picked media must be copied into the app container first.
- **Force-quitting the app kills background uploads.** No workaround. Show a clear in-app message instead.
- Files picked from USB storage are only accessible temporarily (security-scoped). Copy them before the access ends.
- Very large files (tens of GB) from USB are barely workable on iOS. Steer those users to the web uploader.

### Android
- WorkManager jobs stop after ~10 minutes. Long uploads need a **foreground service** with a progress notification.
- Android 14+: foreground service type `dataSync` and its permission are required.
- Android 13+: notification permission and the new granular media permissions (`READ_MEDIA_IMAGES`, `READ_MEDIA_VIDEO`).
- Large files on a USB drive can be **streamed chunk by chunk** directly, without copying to phone storage (Phase 4).

### Both
- Copy-first breaks for big files: most phones cannot spare an extra 50 GB. Check free space before copying, and copy in small batches just ahead of the upload queue.
- If a USB drive is unplugged mid-upload, the source disappears. Handle this as a recoverable error, not a crash.

## 5. Recommended Package

- **`background_downloader`**: handles uploads despite the name. Uses background URLSession on iOS and WorkManager on Android. Actively maintained.
- Avoid `flutter_uploader` (largely unmaintained).
- Phase 4 may need a **custom native uploader** on Android for streaming from USB.

## 6. The Four Phases

### Phase 1: Foreground Photo Upload (prove the flow)

**Goal:** prove end-to-end: pick → upload → server confirms → client sees the files in the User app.

**Scope**
- Photo picker, **photos only**.
- **Up to 10 files**, **20–50 MB cap per file**.
- Upload **while the app is open** (foreground only).
- **Multipart API** from day one.
- Per-file progress bar, per-file retry on failure.
- Basic upload session: group the files into one delivery.

**Out of scope:** background uploads, videos, USB sources, large batches.

**Done when**
- 10 photos upload reliably on both Android and iOS.
- A failed file can be retried without re-uploading the others.
- The client sees the delivery in the User app after server confirmation.

### Phase 2: Background Uploads and Persistent Queue

**Goal:** uploads survive the app going to the background and the app restarting.

**Scope**
- Integrate `background_downloader`.
- **Persisted local upload queue** (task state on device): resume, retry and show progress after restart.
- **3–4 parallel uploads.**
- Android: foreground service + progress notification + Android 13/14 permissions.
- iOS: background URLSession wiring in AppDelegate; copy picked files into the app container before upload.
- In-app notice about force-quit on iOS.
- Raise the limit to **~100 photos** per session.

**Done when**
- 100 photos upload with the app backgrounded on both platforms.
- Killing and reopening the app (not force-quit on iOS) resumes the queue correctly.

### Phase 3: Video with Chunked, Resumable Uploads

**Goal:** reliable video upload for normal-sized files.

**Scope**
- Add videos to the picker.
- **Chunked, resumable multipart uploads.** A dropped connection retries one chunk, not the whole file.
- Per-file cap **2–5 GB**.
- **Wi-Fi-only toggle.**
- Free-space check before copying.

**Done when**
- A 2–5 GB video survives network drops and app backgrounding and completes without restarting from zero.

### Phase 4: Large Files and USB Sources

**Goal:** reach the real requirement: 25 GB photo batches, videos up to ~50 GB.

**Scope**
- **Android:** stream directly from the USB drive chunk by chunk, no copy. Likely a custom native uploader.
- **iOS:** support USB within the temporary-access limit; for the largest files, point users to the web uploader.
- **Large multipart chunks (~64–100 MB).** S3 allows at most 10,000 parts per file; 100 MB chunks cover ~1 TB.
- Batch copying for big photo sets (copy a few ahead of the upload queue, never all at once).
- Graceful handling of a drive being unplugged mid-upload.
- Raise caps toward 25–50 GB.

**Done when**
- A 25 GB, 100-photo batch from a USB drive completes on Android.
- A large video streams from USB on Android without filling phone storage.

## 7. Server-Side Responsibilities (all phases)

- Confirm completion via the storage callback, then mark the files ready.
- Send a push notification to the User app per **upload session**, not per file.
- Generate thumbnails and previews on the server.
- Enforce per-file size caps on the server too, and reject oversized files **before** the upload starts.

## 8. Open Questions to Confirm Before Phase 1

1. Does the existing multipart API issue **presigned part URLs** (S3/GCS direct), or do parts go through our server?
2. Which storage provider: S3, GCS, or other? (Affects part limits and chunk sizes.)
3. What chunk size does the website use today, and can the mobile app use a different one?
4. Is there an existing "upload session" / delivery concept on the server, or does it need adding?
5. Is there already a completion callback and push notification flow for web uploads?

## 9. Next Steps

1. Share the relevant Flutter code (file manager module, API layer, current multipart calls used by the web).
2. Plan **Phase 1** in detail against the actual code: files to add, packages, platform config, tasks.
3. Repeat the detailed planning for Phases 2, 3 and 4 in turn.
