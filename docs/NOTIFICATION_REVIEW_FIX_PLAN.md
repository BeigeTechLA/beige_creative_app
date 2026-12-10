# Notification Review Fix Plan — commit `d27f6d0`

Created: 2026-12-10. Source: review of Harsh Patel's commit `d27f6d0`
("fix: resolve CP notification module issues", 2026-12-09).

Scope: `lib/features/notification/**`, `test/features/notification/notification_module_test.dart`,
`MIGRATION_LOG.md`, `docs/feature/NOTIFICATION_FEATURE.md`. Uncommitted push/iOS
work on `feature_notification` is out of scope and must not be touched.

## Decisions (answered 2026-12-10)

| # | Question | Decision | Consequence |
|---|----------|----------|-------------|
| Q1 | Mark read on card tap? | **Keep unread on tap** (12-04 rule stands) | Remove `markAsRead` from `_handleNotificationAction` / `openItem`; tap only routes. Drop `failedReadId` retry path. |
| Q2 | Mentions / Payments / Projects / Files categories | **Backend confirmed** | Keep all 7 options; add tests for the lowercase API values. |
| Q3 | "Unread" filter option | **Send to server** | Selecting Unread sends `status=unread`, `category=null`, regardless of tab. Local filter must not hide results under the Read tab. |
| Q4 | Page size | **Always send `page=1&limit=20`** | Restore default `page`/`limit`; server `per_page` overrides when present. |
| Q5 | Items with empty `id` | **Drop them** | Keep DTO behaviour; add a test that documents it. |
| Q6 | Unread filter while Read tab is open | **Auto-switch to Unread tab** | Picking Unread calls `selectTab(unread)` and resets category to All. Server gets `status=unread`; tab, list and CTA stay consistent. Refines Q3. |
| Q7 | Commit strategy | **No commits** | All changes stay uncommitted for the user to review and commit. |
| Q8 | Feedback to Harsh | **Write summary** | Final step: short paste-ready message (findings + decisions). Nothing is sent. |
| Q9 | Verification | **Analyze + full `flutter test`** | Failures outside notifications are listed, not fixed. |

## Review findings → phase mapping

| Finding | Severity | Phase |
|---------|----------|-------|
| #1 Test suite fails to compile | Blocker | 1 |
| #2 Tap marks read, contradicts `3e70792` | Blocker | 3 |
| #3 Mark-read failure blocks navigation silently | Blocker | 3 (removed with Q1) |
| #4 Unread filter is client-only, conflicts with tabs | Major | 4 |
| #5 Re-enabled categories unverified | Major | 4 (tests only, Q2) |
| #6 Empty-id items dropped | Major | 2 (test only, Q5) |
| #7 First request omits page/limit | Major | 2 |
| #8 Unused `NotificationTab.all` | Minor | 4 |
| #9 Mark-read failure clears load-more error | Minor | 3 (removed with Q1) |
| #10 Redundant `.toLocal()` | Nit | 5 |
| #11 "CP" jargon in empty-state copy | Nit | 5 |
| #12 Vague commit msg, no log/doc update | Process | 7 |

## Phases

| Phase | Goal | Files Touched | Done Criteria | Status |
|-------|------|---------------|---------------|--------|
| 1 | Repair test compile: fake repo returns `NotificationPage`, `int?` page/limit; `list.single` → `list.items.single`; mock stubs/verifies match Q4 shape. | `test/features/notification/notification_module_test.dart` | `flutter analyze` clean on module + test; existing tests compile and pass | Completed |
| 2 | Pagination contract: repo/source default `page=1, limit=20` (Q4); loadMore sends `state.pageSize ?? 20`; `canLoadMore` with no metadata falls back to `items.length >= requestedLimit`. Keep empty-id drop (Q5). | `notification_remote_source.dart`, `notification_repository_impl.dart`, `notification_dto.dart`, `notification_page.dart`, `notification_list_providers.dart` | Parser tests: `pagination`, `meta.pagination`, `has_more`, `next_page_url`, no metadata, string numbers, empty-id dropped, duplicate ids | Completed |
| 3 | Tap stays unread (Q1): remove `markAsRead` call + early return from both screens' tap handlers; remove `failedReadId` state, its `copyWith` params and retry branch; `markAsRead` back to `Future<void>`. | `notification_screen.dart`, `notification_section_screen.dart`, `notification_list_providers.dart` | Widget test: tapping a card routes and the repo `markAsRead` is never called; item still Unread | Completed |
| 4 | Filters: `applyCategoryFilter('Unread')` → switch to Unread tab, category reset to All, one fetch with `status=unread` (Q3/Q6); remove the `'Unread'` special cases from `filteredNotifications` and `_query`; remove `NotificationTab.all` + `status=all` branch; keep all 7 categories (Q2). | `notification_list_providers.dart`, `notification_filter_bottom_sheet.dart` | Tests: each of Mentions/Payments/Projects/Files/Shoots/Messages/Meetings sends lowercase category; Unread picked on Read tab → `selectedTab == unread`, category All, one request with `status=unread` | Completed |
| 5 | Cleanup: drop redundant `.toLocal()` in date grouping; CP-neutral empty-state copy (no "CP"). | `notification_screen.dart`, `notification_section_screen.dart`, `empty_notification_widget.dart` | Copy test asserts no "CP"; date-grouping tests still pass | Completed |
| 6 | Coverage for new behaviour: Earlier section on main + section screen; loadMore stops on empty/repeated page; load-more failure → Retry loads next page; search text sync on reopen. | `notification_module_test.dart` | New tests pass | Completed |
| 7 | Docs + verify: `MIGRATION_LOG.md` 2026-12-10 entry; update `NOTIFICATION_FEATURE.md` §12 (categories, Unread filter, pagination contract, Earlier section; tap rule unchanged); `flutter analyze` + full `flutter test` (Q9). No commits (Q7). | `MIGRATION_LOG.md`, `docs/feature/NOTIFICATION_FEATURE.md`, this file | Analyze clean; full suite green or unrelated failures listed; docs match code | Completed |
| 8 | Feedback for Harsh (Q8): paste-ready summary of findings, decisions and what changed. Given in chat; not sent anywhere. | none | Message delivered to user | Completed |

## Manual Test Summary

| # | Step | Expected Result | Edge Cases |
|---|------|-----------------|------------|
| 1 | Open Notifications with 25+ unread | First request `page=1&limit=20`; scroll loads page 2; no duplicates | Server omits pagination → stops when page returns < 20 items |
| 2 | Tap an unread card | Routes to target; item stays in Unread tab; unread count unchanged | Offline → routing still works (no network call on tap) |
| 3 | Switch Unread ↔ Read with search text | Search kept; each tab shows correct list | Rapid switching → no stale results |
| 4 | Filter sheet → each of 7 categories | List matches category; request uses lowercase value | Unread option on Read tab → switches to Unread tab, category All, CTA visible |
| 5 | Have items older than yesterday | "Earlier" section shown; View All lists only older items | Item at yesterday 00:00 → Yesterday, not Earlier |
| 6 | Kill network mid-scroll | Bottom Retry appears; tapping it loads next page | Retry after reconnect does not reload page 1 |
| 7 | Account with zero notifications | Empty state, neutral copy | First load error → error + Retry, not empty state |
| 8 | Mark all as read | Unread empties; Home bell dot clears | API failure → error message, items unchanged |

## Outcome (2026-12-10)

- Phases 1–7 completed; no commits (Q7).
- Extra change: both screens use `pushNotificationServiceProvider` instead of
  `PushNotificationService.instance`, so the tap path can be tested without Firebase.
- Follow-up approved: the Home bell unread dot is now rendered in
  `home_welcome_header.dart`, and `home_screen_test` mocks the counts provider.
- Notification + Home suites: 76/76 pass. Full suite: 881 pass / 3 fail. All 3
  also fail on clean `HEAD`. See `MIGRATION_LOG.md` 2026-12-10.
