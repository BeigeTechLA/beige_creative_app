# File Manager Upload — Open Questions for Backend

> From: CP mobile app team · Date: 2026-12-11
> Context: how the website uploads today → `WEB_UPLOAD_FLOW.md` (same folder).
> Mobile plan that depends on these answers → `UPLOAD_PHASE_PLAN.md`.

## Background (one paragraph)

The CP mobile app will upload photos and videos to the File Manager using the
same flow as the website: `upload-conflicts` → `upload-policies/batch` →
direct form POST to Google Cloud Storage (`beigestorage1`) →
`files-uploaded/batch`. That works for photos and normal-size files today.
Creative partners also need to upload **very large videos (multi-GB, up to
~50 GB)** from phones, often on unstable mobile networks and with the app in
the background. With one request per file, any network drop restarts the
whole file from zero, so we need a **resumable** option for large files.

## Summary

| # | Question | Priority | Blocks mobile | Status |
|---|---|---|---|---|
| B1 | Add an endpoint that starts a GCS resumable upload session per file | **High** | Large video + USB uploads (Phase 3–4) | Open |
| B2 | Does `files-uploaded/batch` work unchanged after a resumable upload? | High | Phase 3 | Open |
| B3 | How should a resumable upload be cancelled? | Medium | Phase 3 | Open |
| B4 | How long is a POST policy from `upload-policies/batch` valid? | Medium | Background uploads (Phase 2) | Open |
| B5 | What are the server-side size limits, and why `fileSize + 1 MB`? | Medium | Validation (Phase 1) | Open |
| B6 | Does one `files-uploaded/batch` call send one notification to the client? | Medium | Phase 1 sign-off | Open |
| B7 | Does `conflictMode: "replace"` overwrite or create a new version? | Low | Phase 1 wording | Open |
| B8 | Can the mobile app call these endpoints with the CP app token as-is? | Low | Phase 1 | Open |

---

## B1 — Resumable upload session endpoint  ·  High

**Question:** Can you add an endpoint that creates a Google Cloud Storage
**resumable upload session** for each file and returns its session URI?

**Why:** Today each file is sent in one request. For a 5–50 GB video on a
phone, a dropped connection, a network switch (Wi-Fi ↔ mobile data) or the OS
pausing the app means starting over. With a resumable session the app sends
the file in chunks and, after any interruption, asks storage how much arrived
and continues from there. The bytes still go straight to storage, never
through the API.

**Proposed contract** (open to your naming):

`POST external-file-manager/upload-sessions/batch`

Request — same fields as `upload-policies/batch`:
```json
{
  "items": [
    {
      "filepath": "wedding_rach_#5012/Post-Production/Raw Footage/clip01.mov",
      "fileContentType": "video/quicktime",
      "fileSize": 21474836480,
      "conflictMode": "skip",
      "revisionSourcePath": "optional"
    }
  ]
}
```

Response — same envelope as `upload-policies/batch`:
```json
{
  "success": true,
  "data": {
    "total": 1, "successCount": 1, "failureCount": 0,
    "items": [
      {
        "filepath": "…/clip01.mov",
        "resolvedFilepath": "…/clip01.mov",
        "success": true,
        "skipped": false,
        "data": {
          "sessionUri": "https://storage.googleapis.com/upload/storage/v1/b/beigestorage1/o?uploadType=resumable&upload_id=…",
          "filepath": "…/clip01.mov",
          "expiresAt": "2026-12-18T05:24:01Z"
        }
      }
    ]
  }
}
```

Server side: create the session with the same object key
(`Website_Shoots_Flow/…`), content type and size limit as the POST policy, so
the app never needs storage credentials.

Client side (for reference): `PUT sessionUri` chunks with `Content-Range`
(multiples of 256 KiB, default 8 MiB). To resume, it sends
`Content-Range: bytes */<total>`, reads the `308` + `Range` response, and
continues. Session URIs stay valid for 7 days, so uploads also survive app
restarts.

**Need from you:** agree / adjust the contract, plus an ETA.

---

## B2 — Register after resumable upload  ·  High

**Question:** After a file finishes via a resumable session, can the app
register it with the existing `files-uploaded/batch` call, unchanged (same
body: `items[{filepath, fileContentType, fileSize, fileName,
revisionSourcePath?}]` + `userId`, `authorName`, `userEmail`)?

**Why:** One register path for both upload types keeps mobile and web
consistent (author, `editStatus`, thumbnails, notifications).

---

## B3 — Cancelling a resumable upload  ·  Medium

**Question:** When the user cancels, should the app:
- (a) `DELETE` the session URI directly (GCS supports this), or
- (b) call a new endpoint, e.g. `POST external-file-manager/upload-sessions/cancel` with `{ filepath }`?

**Why:** So no half-uploaded objects or stale records remain. (GCS discards
abandoned resumable sessions on its own after 7 days either way.)

---

## B4 — POST policy validity  ·  Medium

**Question:** How long is the signed POST policy from `upload-policies/batch`
valid (the `policy` expiration)? Is it configurable?

**Why:** Phones queue uploads in the background, and the OS may start them
minutes later. The app will request policies just before each upload and
re-request on `403`, but we need to know the window to size the queue.

---

## B5 — Size limits and the `+1 MB`  ·  Medium

**Questions:**
1. The website always sends `fileSize = real size + 1 MB` to
   `upload-policies/batch`. What does the extra 1 MB protect against? Should
   the app do the same?
2. Is there a server-side **max file size** or **max files per batch**? If
   so, what are the values?

**Why:** The app should reject oversized files **before** upload starts, using
the same limits as the server, instead of failing half-way.

---

## B6 — One notification per delivery  ·  Medium

**Question:** When the app registers, e.g., 80 files in one
`files-uploaded/batch` call, does the client get **one** email / push for the
delivery, or one per file? What happens if a batch is split across several
calls (the website splits at 100 files)?

**Why:** Product requirement: the client sees one delivery with one
notification, not one per file.

---

## B7 — Meaning of `conflictMode: "replace"`  ·  Low

**Question:** When a file with the same name exists and the app sends
`conflictMode: "replace"`, is the old file overwritten, or kept as a previous
version?

**Why:** Wording in the app's "Replace / Skip" prompt.

---

## B8 — Mobile access with CP token  ·  Low

**Question:** Can the CP mobile app call `upload-conflicts`,
`upload-policies/batch` and `files-uploaded/batch` with its existing CP auth
token exactly as the website does (CP and Client roles)? Any rate limits we
should respect for batches of 100+ files?

**Why:** Confirms no extra auth or app-specific endpoint is needed.

---

## FYI (no answer needed)

- The website sends file paths with a double slash
  (`wedding_rach_#5012//Post-Production/…`). The server corrects it through
  `resolvedFilepath`, so it works, but it may be worth fixing in the website.
- The mobile app will always register files using the server-returned path
  (`resolvedFilepath` / `data.filepath`).
