# How the Beige Website Uploads Files (File Manager)

> Audience: backend team + mobile team. Plain-language walkthrough of the
> upload flow the website (`dev.beige.app`) uses today, with the exact API
> calls, plus what the mobile app needs next.
>
> Source: live capture of one upload on dev (2026-12-11, CP account, project
> `#5012`, folder `Post-Production/Edits/Revisions/Version1`, file
> `IMG_9266.PNG`, 226 KB) and the website's upload code
> (`fileManagerApi` + Upload Files modal). Secrets, signatures and personal
> emails are removed below.

---

## 1. The short version

1. **"Are any of these names taken?"** — the website asks the API whether the
   selected file names already exist in the folder.
2. **"Give me permission to upload."** — the API returns, for each file, a
   **signed upload form** for Google Cloud Storage (a URL + a set of form
   fields). The API never receives the file itself.
3. **"Send the file to storage."** — the browser posts the file straight to
   Google Cloud Storage using that signed form.
4. **"I'm done, please register it."** — the website tells the API which files
   landed, plus who uploaded them. The API creates the file records, and the
   file appears in the folder with a server-generated thumbnail.

One file = one storage request. There is no chunking and no resume: if the
connection drops mid-file, that file starts again from zero.

```mermaid
sequenceDiagram
    participant W as Website
    participant API as Beige API (api.dev.beige.app/v1)
    participant GCS as Google Cloud Storage (bucket beigestorage1)
    W->>API: 1. POST external-file-manager/upload-conflicts
    API-->>W: exists? + resolvedFilepath
    W->>API: 2. POST external-file-manager/upload-policies/batch
    API-->>W: per file: url + signed form fields
    W->>GCS: 3. POST https://storage.googleapis.com/beigestorage1/ (form: fields + file)
    GCS-->>W: 201 Created (XML)
    W->>API: 4. POST external-file-manager/files-uploaded/batch (+ userId, authorName, userEmail)
    API-->>W: created: true, file id
    W->>API: 5. GET workspace/{id}/files + POST file-view-urls (refresh + thumbnails)
```

---

## 2. Step by step

Base URL: `https://api.dev.beige.app/v1/` · Auth: `Authorization: Bearer <user token>`.

### Step 1 — Duplicate-name check

`POST external-file-manager/upload-conflicts`

The user picks files. Before anything else, the website checks whether a file
with the same name already exists in the destination folder.

Request:
```json
{
  "items": [
    {
      "filepath": "wedding_rach_#5012//Post-Production/Edits/Revisions/Version1/IMG_9266.PNG",
      "fileName": "IMG_9266.PNG"
    }
  ]
}
```

Response:
```json
{
  "success": true,
  "data": {
    "total": 1, "conflictCount": 0, "failureCount": 0,
    "items": [
      {
        "filepath": "wedding_rach_#5012//Post-Production/…/IMG_9266.PNG",
        "resolvedFilepath": "wedding_rach_#5012/Post-Production/Edits/Revisions/Version1/IMG_9266.PNG",
        "fileName": "IMG_9266.PNG",
        "exists": false,
        "entry": null,
        "success": true
      }
    ]
  }
}
```

What the website does with it:
- If any file `exists: true`, it pauses and asks the user per file:
  **Replace** or **Skip**. That choice becomes `conflictMode` in step 2.
- If the check itself fails, the website stops the whole upload ("so existing
  files are not overwritten").
- Note: the server cleans the path (removes the double slash) and returns it
  as `resolvedFilepath`.

### Step 2 — Ask for upload permission (signed upload forms)

`POST external-file-manager/upload-policies/batch` — sent in groups of **50 files**.

Request:
```json
{
  "items": [
    {
      "filepath": "wedding_rach_#5012//Post-Production/Edits/Revisions/Version1/IMG_9266.PNG",
      "fileContentType": "image/png",
      "fileSize": 1275033,
      "conflictMode": "skip"
    }
  ]
}
```

- `fileSize` is the **real size + 1 MB** (226 457 + 1 048 576). The website
  always adds this headroom.
- `conflictMode`: `"skip"` or `"replace"`.
- Optional `revisionSourcePath`: sent only in the "upload revision" flow, to
  link the new file to the file it revises.

Response:
```json
{
  "success": true,
  "data": {
    "total": 1, "successCount": 1, "failureCount": 0,
    "items": [
      {
        "filepath": "wedding_rach_#5012/Post-Production/Edits/Revisions/Version1/IMG_9266.PNG",
        "resolvedFilepath": "wedding_rach_#5012/Post-Production/Edits/Revisions/Version1/IMG_9266.PNG",
        "success": true,
        "skipped": false,
        "data": {
          "success": true,
          "url": "https://storage.googleapis.com/beigestorage1/",
          "filepath": "wedding_rach_#5012/Post-Production/Edits/Revisions/Version1/IMG_9266.PNG",
          "filePath": "Website_Shoots_Flow/wedding_rach_#5012/Post-Production/Edits/Revisions/Version1/IMG_9266.PNG",
          "fields": {
            "key": "Website_Shoots_Flow/wedding_rach_#5012/Post-Production/Edits/Revisions/Version1/IMG_9266.PNG",
            "Content-Type": "image/png",
            "success_action_status": "201",
            "policy": "<signed>",
            "x-goog-algorithm": "GOOG4-RSA-SHA256",
            "x-goog-credential": "<signed>",
            "x-goog-date": "20261211T052401Z",
            "x-goog-signature": "<signed>"
          }
        }
      }
    ]
  }
}
```

What the website does with it:
- `data.url` + `data.fields` present → ready to upload.
- `data.skipped: true` → file marked "Skipped duplicate", not uploaded.
- Item missing or `success: false` → file marked "Failed to prepare upload policy".
- The storage key is prefixed with `Website_Shoots_Flow/` by the server. The
  client never builds it; it just sends `fields.key` back.

### Step 3 — Upload the file to Google Cloud Storage

`POST https://storage.googleapis.com/beigestorage1/` — `multipart/form-data`, no Beige auth header.

Form body, in this order:
```
success_action_status = 201
Content-Type          = image/png
key                   = Website_Shoots_Flow/…/IMG_9266.PNG
x-goog-date           = 20261211T052401Z
x-goog-credential     = <signed>
x-goog-algorithm      = GOOG4-RSA-SHA256
policy                = <signed>
x-goog-signature      = <signed>
file                  = <the file bytes>     ← must be last
```

Response: **`201 Created`** with an XML body (`<PostResponse><Location>…<Bucket>beigestorage1</Bucket><Key>…</Key>…`).

Website behaviour:
- **3 files upload at the same time.**
- Each file gets **up to 3 tries**, waiting 0.8 s then 1.6 s between them.
- Upload progress bar per file.
- **Cancel** stops all in-flight storage requests.

### Step 4 — Register the uploaded files

`POST external-file-manager/files-uploaded/batch` — sent in groups of **100 files**, with the same 3-try retry.

Request:
```json
{
  "items": [
    {
      "filepath": "wedding_rach_#5012/Post-Production/Edits/Revisions/Version1/IMG_9266.PNG",
      "fileContentType": "image/png",
      "fileSize": 226457,
      "fileName": "IMG_9266.PNG"
    }
  ],
  "userId": "642",
  "authorName": "<uploader display name>",
  "userEmail": "<uploader email>"
}
```

- `filepath` is the **server-returned path** from step 2, not the one the
  client built.
- `fileSize` is the **real size** (no +1 MB here).
- `userId` / `authorName` / `userEmail` come from the logged-in user. The
  server uses them as the file's **author** in listings.

Response:
```json
{
  "success": true,
  "data": {
    "total": 1, "successCount": 1, "failureCount": 0,
    "items": [
      {
        "filepath": "wedding_rach_#5012/Post-Production/Edits/Revisions/Version1/IMG_9266.PNG",
        "success": true,
        "created": true,
        "data": {
          "id": "6b1b88f3e47cc6c43771948c",
          "path": "wedding_rach_#5012/Post-Production/Edits/Revisions/Version1/IMG_9266.PNG",
          "name": "IMG_9266.PNG",
          "size": 226457,
          "contentType": "image/png"
        }
      }
    ]
  }
}
```

A file with `success: false` here is shown as "Metadata save failed. Retry failed files."

### Step 5 — Refresh

The website reloads the folder (`GET external-file-manager/workspace/{externalId}/files?phase=post&path=…`)
and asks for thumbnails (`POST external-file-manager/file-view-urls` with
`thumbnail: true`). The new file shows `author` = uploader and
`metadata.editStatus: "uploaded"`. Thumbnails are generated by the server.

---

## 3. Facts worth knowing

| Fact | Detail |
|---|---|
| Storage | Google Cloud Storage, bucket `beigestorage1`, V4 signed **POST policy** |
| File bytes path | Client → Google Cloud Storage directly. API only signs and registers. |
| Requests per file | 1 storage request (whole file). No chunks, no resume. |
| Batch sizes | 50 per permission call, 100 per register call |
| Parallel uploads | 3 (website env `NEXT_PUBLIC_FILE_UPLOAD_PARALLELISM`) |
| Retry | 3 tries, 0.8 s / 1.6 s backoff |
| Size limit in website | None checked client-side (empty files rejected) |
| Other variants in the API | Single-file: `upload-policy`, `file-uploaded`. Shared-link uploads: `share/{token}/upload-policies/batch`, `share/{token}/files-uploaded/batch` |
| Website bug (FYI) | Website sends paths with a double slash (`#5012//Post-Production`); server fixes it via `resolvedFilepath` |

---

## 4. What the mobile app needs from backend

The mobile app will reuse steps 1–4 exactly as above for photos and
normal-size files. For very large videos (multi-GB, up to ~50 GB) on phone
networks, "one request per file, restart on drop" is not workable. We need
**resumable uploads**.

| # | Ask | Why |
|---|---|---|
| B1 | **New endpoint to start a Google Cloud Storage resumable upload session** per file, e.g. `POST external-file-manager/upload-sessions/batch` with the same body as step 2 (`filepath`, `fileContentType`, `fileSize`, `conflictMode`, optional `revisionSourcePath`). Response per file: `sessionUri` (+ `resolvedFilepath`, `skipped`). Backend creates the session server-side (same object key, content type and size limit as the POST policy). | App uploads the file in chunks to `sessionUri` (`PUT` + `Content-Range`). After a drop it asks storage how much arrived and continues from there. Session URIs are valid for 7 days, so they also survive app restarts. |
| B2 | Confirm `files-uploaded/batch` works unchanged after a resumable upload (same body as step 4). | Keeps one register path for both upload types. |
| B3 | Optional: `POST external-file-manager/upload-sessions/cancel` (or document that the client may `DELETE` the session URI). | Clean cancel. Google Cloud Storage also discards abandoned sessions on its own after 7 days. |
| B4 | How long is the POST policy (step 2) valid? | Background uploads on phones can start minutes later. App will request policies just before each upload and re-request on `403`, but needs the window. |
| B5 | What does the `+1 MB` on `fileSize` protect against? Is there a server-side max file size / batch size we should enforce in the app too? | Mirror server limits in the app so users see errors before uploading. |
| B6 | Does one `files-uploaded/batch` call send **one** notification/email to the client (not one per file)? | Brief requires one notification per delivery. |
| B7 | `conflictMode: "replace"` — does it overwrite, or create a new version? | App needs the right wording in the Replace/Skip prompt. |

With B1, the app can do everything the brief asks (background, resume after
network drops, 50 GB videos, USB sources) without proxying bytes through the
API.
