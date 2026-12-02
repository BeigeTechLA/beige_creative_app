# AI Handoff Context

Shared context for Claude Code and Codex. This file exists to prevent context
drift when switching tools.

Last updated: 2026-11-13 (Shoot Details sticky header — see section below).

## Shoot Details sticky header — 2026-11-13

User approved `docs/feature/SHOOT_DETAILS_STICKY_HEADER_PLAN.md`. Shoot Details
now uses a collapsing photo and pinned charcoal toolbar, with a plain 48-point
back target and collapsed project title. This supersedes the November 4
non-sticky preference for this screen. Keep the top contrast overlay attached
to the toolbar, outside the scrolling photo, so bright images remain safe
through intermediate collapse states. No Share/Favourite actions were added.
The referenced Figma creator profile is not present in this CP repository.

Navigation still pops to the caller or falls back to named Shoots when the
button has no history; SDK MaterialPage routing is retained. Focused host tests
pass 23/23, including white-image contrast at four offsets and real-screen
back/gesture cases; scoped analysis is clean. Native iOS simulator navigation
passes 29/29 on iOS 27.0. Physical-device,
native Android, landscape and authenticated live-data smoke remain pending;
see the linked plan for details.

## AGP 9 upgrade (new, 2026-10-30)

Separate standalone effort, canonical plan: `docs/upgrade/AGP9_UPGRADE.md`.
Not a migration phase. Phase 0 dep audit = GREEN (no blockers, 3 watch items:
`android_file_picker`, `open_file_android`, `jni`). Phases 1+2 executed together
(AGP 8.11→9.0.1, Gradle 8.14→9.1.0, gms 4.4.2→4.5.0, crashlytics 3.0.2→3.0.7)
in **legacy-compat mode** (`android.builtInKotlin=false`, `android.newDsl=false`).
Built-in-Kotlin flip = Phase 3, not yet done. **Builds must use JBR 21** (set
`JAVA_HOME`); the AS-bundled JDK 25 exceeds Gradle 9.1's Java range and also
causes the AS "Gradle 8.14 incompatible with JVM 25" import error — fix is to
set the IDE Gradle JDK to 21/17.

## Standalone Flutter upgrade — current status

Canonical plan: `docs/upgrade/FLUTTER_IOS27_UPGRADE.md`. This work is separate
from the migration phases. U-01–U-10 are implemented on Flutter 3.47.0 / Dart
3.13.0. **U-11 iOS 27 / Xcode 27 cutover remains skipped by user decision.**
The app privacy manifest remains in place; release data disclosures still need
confirmation before distribution.

The user stopped Claude's parallel work and assigned the remaining U-12 work to
Codex. **749/749 unit, widget and golden tests pass** with coverage; full-project
`flutter analyze --no-pub --fatal-infos` reports no issues. The unsigned dev iOS
build passes. Coverage is **11209 / 21804 = 51.41%**, below the unchanged 70% CI gate.

Remaining regression fixes updated stale route/analytics/loading/drawer test
expectations and removed the login test's global Flutter-error suppression.
Claude's Riverpod migrations, retry fix and regenerated goldens are preserved.
Both integration entry points now use `IntegrationTestWidgetsFlutterBinding`.
The macOS Firebase lockfile was updated to 12.19.0 after its old 11.15.0 pin
blocked native integration execution; Flutter also raised macOS minimum to 12.0.
Native macOS compilation passed, but login/logout execution did not complete:
Flutter reported `Failed to foreground app; open returned 1`. The runner was
interrupted at the user's stop request; cancellation emitted stream/sink shutdown
errors. Neither native journey is marked passed. Resume at the upgrade plan's
**U-12 takeover report — paused 2026-10-21**, which contains the exact command.

**Work is paused at the user’s request. U-12 remains open** for native integration, real-device smoke and Android/iOS CI verification.
Coverage lift belongs to Phase 6.14 / 6.13 and is still pending. CocoaPods remains
the native dependency manager: local SPM is disabled and iOS CI explicitly
runs `flutter config --no-enable-swift-package-manager` before resolving packages.
As of 2026-10-29, `pubspec.yaml` also sets
`flutter.config.enable-swift-package-manager: false`, making this choice portable
across checkouts and avoiding the Google Maps SPM compatibility warning.
Do not treat old log entries or the earlier parallel ownership note as current.

## Read Order

Every AI session should read:

1. `docs/AI_HANDOFF.md`
2. `CLAUDE.md` or `AGENTS.md`, depending on the tool
3. `docs/phase6/README.md`
4. The active task file in `docs/phase6/`
5. Latest relevant `MIGRATION_LOG.md` entries
6. Current source files before editing

## Migration Status

- Phase 1: complete. Audit output lives in `docs/audit/`.
- Phase 2: complete. Folder casing, security hotfixes, env secrets, CI, and target folders are done.
- Phase 3: complete. Foundations are in place.
- Phase 4: **complete**. `23 / 23` tasks done.
- Phase 5: **complete** — `8 / 8` tasks done. Tasks `5.01`–`5.08` closed 2026-05-31.
- Phase 6: in progress — 13 / 15 tasks done. Tasks 6.01 (test helpers) closed 2026-05-31; 6.02–6.12 closed 2026-06-03. 6.13 implementation is in place but the task remains 🟡 pending the first GitHub Actions Android/iOS run and coverage lift: `.github/workflows/ci.yml` now runs `flutter test --coverage`, uploads LCOV, writes a summary, and enforces `COVERAGE_MINIMUM=70`; `.github/workflows/integration.yml` runs Android emulator + iOS simulator integration tests on `push` to `main`. Current refreshed LCOV is `11209 / 21804 = 51.41%`, so the new gate will fail until coverage is raised. 6.11 added the login → home → logout journey; 6.12 added signup1 → signup2 → signup3. Both integration files now use `IntegrationTestWidgetsFlutterBinding`; see the standalone upgrade report for current execution results. Next: `6.14` (models/utils/validators tests) and first remote CI feedback for `6.13`.
- Task 6.15 (Location service + Google Maps consolidation) is 🟢 complete. Native iOS Maps wiring is fixed and aligned with rotated keys. LocationService and LocationException are fully unit tested (all 9 test cases passing) and verified clean.
- Meetings UI Card & Create Meeting Screen redesign: complete as of 2026-06-09, matching Option 1 of the mockup specifications.
- Messages UI sidecar plan (`docs/feature/MESSAGES_UI_PLAN.md`): M1–M5 are complete as of 2026-06-09. M5 added motion polish, a11y labels/touch-target fixes, message goldens, and widget tests. M6 remains pending for real REST + socket.io integration and is outside the completed UI scope.
- Messages post-login logout fix (2026-06-16): `AuthRepositoryImpl` now persists a `UserSnapshot` from `data.crew_member` when `data.user` is absent, matching the documented real login shape. `MessagesRemoteSource` no longer turns a missing local user snapshot into `UnauthorizedException`; it uses an empty `currentUserId` only for DTO ownership/read derivation. Real REST 401s still map through Dio and can trigger the existing logout path.
- Messages socket host correction (2026-06-16): live probes showed `https://api.dev.beige.app/socket.io/?EIO=4&transport=websocket` returns Express 404 `Route not found`, while `https://api2.dev.beige.app/socket.io/?EIO=4&transport=polling` returns an Engine.IO open packet and WebSocket upgrade returns HTTP 101. `Env.socketUrl` dev default is now `https://api2.dev.beige.app`, with `CHAT_SOCKET_URL` dart-define override support; `MessagesSocketSource` sets path `/socket.io` and WebSocket-only transport.
- Messages self-healing logout & inside-bubble headers (2026-06-16): Caught `UnauthorizedException` in messages and chat thread providers to automatically invoke `authStateProvider.notifier.logout()` to resolve retry/reload bugs. Relocated sender headers inside the message and audio bubbles, styling them with bold uppercase name text and title-cased role badge pills.
- CP login/status routing (2026-08-12): login now fails closed unless `is_registration_complete` is `0/1`, `is_crew_verified` is `0/1/2`, and a crew identity is present. Incomplete users enter signup step 1; pending users land on Home behind a non-dismissible `ApplicationUnderReviewCard` dialog and can otherwise access only profile routes; approved users have full access; rejected users land on the revised support/logout screen. Profile refresh preserves or updates the persisted status flags, and offline state does not bypass these guards.
- Real login-response compatibility (2026-08-13): `AuthRepositoryImpl` accepts canonical account flags from `data` or nested `data.user`, including boolean `is_registration_complete` and `is_crew_verified` values (mapped to internal `0/1` integers). It also supports boolean `is_crew_profile_completed` as a registration-complete alias and reads `user.crew_member_id`. Canonical numeric fields remain supported and unknown/missing statuses still fail closed.
- Pending-review profile edits (2026-08-13): profile-details refresh preserves account-status and crew-identity fields in `UserSnapshot`, preventing the router from treating profile navigation as a status-less session and redirecting to Login. Pending users may view and update all profile sections while non-profile areas remain guarded. Profile responses also normalize boolean status flags to `0/1`.
- Signup resume + temporary unverified auth (2026-08-13): incomplete/pending/rejected login tokens and user snapshots live in a dedicated Riverpod process-memory session, separate from `CompositeSessionStore`; the network layer prefers this token for current-run guarded calls, but an app kill/restart returns to Login. For `is_registration_complete == 0`, backend `is_step_2_complete == 1` resumes Signup Step 3 and `0`/missing resumes Step 2; both screens restore crew identity/profile data, and successful Step 2 updates the temporary flag. Step 2 binds saved primary roles, experience, hourly rate, bio, skills, and equipment from `POST creator/get-profile-detail`, retaining backend IDs for resubmission. Working-distance API capitalization variants are canonicalized to exact dropdown values. A loaded remote photo satisfies validation; `profile_photo` multipart data is sent only for a newly selected replacement. Profile/Home refreshes keep pending state temporary and promote the token/user to persistence only if the server reports approval.

Active Phase 6 entry-point: `docs/phase6/README.md`.

## File Manager real-data activation (2026-09-07)

Image-preview update (2026-09-10): the user's request supersedes the old
no-inline-image policy. `isImageFile` centralizes extension detection;
`FmImagePreview` and `fileImagePreviewProvider` render image previews in every
file card and the preview sheet, using provided previews or signed view URLs.
Unsupported codecs/request failures retain placeholders. Live device image
verification is pending.
Preview caching now uses value-based file keys, a bounded five-minute URL
keep-alive (shortened by server expiry), and stable version/metadata-based image
cache keys so scrolling does not repeatedly sign/download the same image.

`useDummyFileManagerProvider` now defaults to `false` for all File Manager
repositories. Historical stub/dummy-default notes below are superseded by
`docs/feature/filemanager/FILE_MANAGER_API_PLAN.md`. Simulated upload progress
and fabricated files were removed; Upload reports unavailable pending FM8.
Authenticated backend validation on device remains pending.

## File Manager sharing follow-up (2026-09-21)

FM9.03 now binds the existing share sheet to authenticated create/get/revoke
and access-log calls using `SharesRepository` and `sharesNotifierProvider`.
Workspace and production-phase roots support public view/download links and
email invitations with view/download or upload/download. Successful mutations
update access; create refreshes to resolve the numeric revoke ID. GET schemas
are provisional pending response examples, and nested-folder sharing stays
disabled until its scope contract is confirmed. See the FM9.03 follow-up in
`docs/feature/filemanager/FILE_MANAGER_API_PLAN.md`; overall task remains partial.
Verification: 68 File Manager tests pass; scoped static analysis is clean.

## Current Architecture

- App startup: `lib/main_dev.dart` / `lib/main_prod.dart` call `startApp(Environment)` in `lib/main.dart`.
- `startApp` initializes `Env`, Firebase, prefs, `SessionStore`, and mounts `ProviderScope`.
- Root widget: `lib/app/app.dart`.
- Router: `routerProvider` in `lib/app/router.dart`.
- Session: `SessionStore` via `sessionStoreProvider`. `SharedService` shim deleted in 5.01.
- Network: `DioClient` via `dioClientProvider`, with Auth, Retry, Error, and Logging interceptors.
- Legacy `ApiService` facade deleted in 5.01. All call sites now use `Env.imageUrl` for image URL construction and `_client.dio` directly for multipart uploads.
- Design tokens: `AppColors`, `AppTextStyles`, `AppSpacing`, `AppRadii`, `AppShadows`, `AppDurations`, `AppAssets`.
- Feature modules: `lib/features/<feature>/{data,domain,presentation}`.

## Established Phase 4 Coding Pattern

For migrated features:

- Create a domain repository contract under `domain/repositories/`.
- Create a data repository implementation under `data/repositories/`.
- Expose repository and notifier providers under `presentation/providers/`.
- Use immutable state classes with `copyWith`.
- Riverpod 3: use `Notifier` / `AsyncNotifier` with `.autoDispose` provider builders; family notifiers receive their argument through the constructor.
- Screens are `ConsumerWidget` or `ConsumerStatefulWidget`.
- Screens use `ref.watch` for state and `ref.read(provider.notifier)` for commands.
- Use `ref.listen` in widgets for user-visible side effects like snackbars, route changes, and sheet dismissal.
- Keep `BuildContext` out of repositories and notifiers.
- Keep controllers in widgets when they are only UI lifecycle state; notifiers own parsed values, status flags, and API state.

Known deviation to be aware of:

- Phase 4 docs say repositories should use `ExceptionHandler.guardAsync()`, but several migrated repositories currently throw and let notifiers catch/log. If changing this, do it deliberately and consistently for the active feature, then log the decision.

## Completed Home Migration (4.15 + 4.16)

Group D is complete. Home now uses:

- `lib/features/home/domain/repositories/home_repository.dart` (contract)
- `lib/features/home/data/repositories/home_repository_impl.dart` (Dio-backed)
- `lib/features/home/presentation/providers/home_state.dart` (combined immutable state)
- `lib/features/home/presentation/providers/home_notifier.dart` (AutoDisposeNotifier, Future.wait, partial-failure resilient)
- `lib/features/home/presentation/screens/home_screen.dart` (ConsumerStatefulWidget)
- 9 decomposed widgets under `presentation/widgets/`

## Verification Baseline

Most recent check (post Messages socket reflection fix):

- `flutter analyze --fatal-infos`: 0 issues. CI enforces fatal infos on every PR.
- `flutter test`: 519 / 521 passing (2 pre-existing shoots_repository_impl_test.dart failures persist).
- `flutter test test/features/messages/presentation/screens/messages_screen_test.dart`: 3 / 3 passing.
- `flutter test test/golden/messages_test.dart`: 3 / 3 passing.
- `flutter test integration_test/login_logout_test.dart -d macos`: 1 / 1 passing.
- `flutter test integration_test/signup_flow_test.dart -d macos`: 1 / 1 passing.
- `pubspec.yaml`: 4 deps dropped in 5.02 (`http`, `flutter_stripe`, `image_cropper`, `photo_view`). 9 packages removed from resolution.
- All network image sites now use `CachedNetworkImage` / `CachedNetworkImageProvider` (5.03).
- `lib/` is comment-clean: 0 `/* */` blocks; only 1 scoped `TODO(messaging)` remaining. `lib/service/config.dart` deleted (unused `AppConfig`).
- Lint set locked: `flutter_lints: ^6.0.0` base. `camel_case_types` re-enabled (default). `constant_identifier_names` permanently disabled with documented WHY (asset/API constants mirror server-side snake_case).
- Validation regex consolidated (5.06): `lib/core/utils/validators.dart` owns `kEmailPattern` / `kPlusCodePattern` + `isValidEmail` / `isPlusCode`.
- Model class names normalized (5.07): inner `Data` classes are now feature-prefixed (`DashboardCountData`, `ShootCountData`, `CreatorDashboardData`, `MyProfileData`, `ShootsData`); all model wrappers are PascalCase (`MyProfileModel`, `ShootStatusModel`, `UpcomingShootsModel`, `UpcomingShootDatum`, `UpcomingShootViewModel`); `CancelScreen` → `ShootCancelledScreen`.
- Router split (5.08): `lib/app/router.dart` is now a 165-LOC orchestrator. Feature routes live in `lib/features/<feature>/presentation/routes/<feature>_routes.dart` and are spread into the root route list. Splash + onboarding + the 5-tab `StatefulShellRoute` stay inline (global lifecycle). Deep-link/typed-param wiring deferred.
- Test helpers (6.01): `test/helpers/` now exposes `pumpProviderApp` + `pumpRouterApp`, `MockDioClient` / `MockSessionStore` / fake-session-backends (mocktail), and `test_data.dart` JSON fixture builders (`loginResponse`, `profileResponse`, `dashboardCountResponse`, `shootCountResponse`, `shootsListResponse`, `singleShootJson`, `errorResponse`).
- Repo unit tests (6.02 + 6.03): pattern is to mock `DioClient` and stub `.dio` to return a `MockDio`, then `verify(...).captured` the path/body each repo method sends. Live repos throw `Exception` (not `Either`), so tests assert `throwsA(...)` for envelope-error branches and `throwsA(isA<DioException>())` for 401 / 5xx / cancel. Cancel-path simulates `DioException(type: DioExceptionType.cancel)`; no `CancelToken` is plumbed through the repo layer today. **Exceptions to the throws pattern**, pinned by tests: `AvailabilityRepositoryImpl.fetchMonth` returns `{}` on envelope-error / non-Map payload (does NOT throw), and `AvailabilityRepositoryImpl.createAvailability` is fire-and-forget (never inspects `response.data`). `FileManagerStubRepository` is the live impl for file_manager (no backend yet) — tests pin the hardcoded stub shape.
- Integration tests (6.11 + 6.12): use vm-mode `TestWidgetsFlutterBinding.ensureInitialized()` so they run under `flutter test ... -d macos`. They mount minimal route harnesses instead of the full production router when the journey only needs a small route set. Dio is mocked; UI, Riverpod Notifiers, repositories, and route extras are real. For signup, native picker outcomes are seeded through `SignupNotifier` because `CommonUploader`, `FilePicker`, Google Places, and Google Maps do not expose injection seams; Geolocator channels are stubbed only to keep `SignUp1Screen` mount hermetic.

Do not assume this remains current after further edits; rerun checks after changes.

## Logging And Status Protocol

After each task:

- Update the task checklist/status in the active `docs/phase6/` task file and board.
- Add a `MIGRATION_LOG.md` entry with:
  - task id and title
  - changed files
  - decisions/deviations
  - verification commands and results
  - remaining risk or follow-up
- Update this file when:
  - active task changes
  - the canonical coding pattern changes
  - a discrepancy between Claude and Codex behavior is discovered
  - a deferred item becomes active

## Shared session expiry (2026-09-29)

Backend responses through `dioClientProvider` expire the session only when the
top-level `code` is exactly `SESSION_EXPIRED` or `TOKEN_INVALID`, on both HTTP
success and error responses. `TOKEN_MISSING`, absent/unknown codes, HTTP status
alone, and message text do not trigger logout. This supersedes the earlier
status-only 401 policy. Messages/Meetings no longer expire sessions on generic
`UnauthorizedException`; the shared interceptor owns this decision.
`AuthStateNotifier.expireSession()` revokes Riverpod auth state so the router
redirects protected routes to Login and clears temporary/persisted auth,
cached user snapshot, restoration, drafts and telemetry. Cleanup is shared
with explicit logout and deduplicated until `markLoggedIn`; automatic expiry
emits no user-initiated logout event. Storage cleanup failures are logged.
Direct storage transfers and sockets remain outside this HTTP policy;
real-device/backend verification remains pending.

## Upgrade parallel coordination (2026-10-21)

Claude owns U-12 test migration/generation and related regression fixes. Codex
completed a separate CI/native configuration review and added an iOS-only
`flutter config --no-enable-swift-package-manager` step to integration CI before
dependency installation, preserving the verified CocoaPods/Crashlytics setup.
Production Dart analysis, YAML/order checks, plist lint, and diff whitespace
checks pass. No tests or production Dart files were edited by Codex in this pass.
See the U-12 parallel review in `docs/upgrade/FLUTTER_IOS27_UPGRADE.md`.
Full-suite results remain with Claude; simulator binding/remote CI and real-device
smoke remain unverified. U-12 is active; U-11 remains skipped. The earlier
"Next: U-06" sentence above is stale and superseded by this status.

## App-wide iOS swipe-back follow-up (2026-11-04)

Canonical plan: `docs/upgrade/IOS_SWIPE_BACK_FIX_PLAN.md`. **Implemented;** Phases
1–4 and 6 (review/handoff) complete. Phase 5 open only for interactive human
gesture QA (Q01–Q18) and physical-device smoke.

Root cause: GoRouter 18.1.1 detects the separate `material_ui.MaterialApp`, while
this app uses SDK MaterialApp, so its WidgetsApp fallback created
`NoTransitionPage`s with no Cupertino edge-swipe detector. Verified by an iOS
edge-swipe diagnostic that fails with the default page and passes with an
explicit SDK `MaterialPage`.

**Page convention (new cross-tool rule):** ordinary GoRoutes must create pages
explicitly through `lib/app/route_page_builder.dart`, not via `builder:`. Use
`pageBuilder: appPageBuilder((context, state) => Screen())` for ordinary routes
and `appRoutePage(state, child)` for the shell page. The helper preserves
`state.pageKey`, route name, path+query arguments and a `restorationId` derived
from the page key. All 45 ordinary routes + the StatefulShellRoute page use it;
the shoot-cancellation `CustomTransitionPage` is the one intentional exception
(keep its opacity/barrier/slide). Do not reintroduce bare `builder:` for a
swipe-eligible route. `state.extra` parsing stays inside feature builders.
Branch state, navigator ownership, guards and redirects are unchanged; drawer
items switch branches while the profile card pushes a route.

Verification: full suite 761/761; `flutter analyze --no-pub --fatal-infos` clean;
native integration `integration_test/navigation_back_test.dart` 14/14 on both
iOS 27 sim and Pixel 9 API 36 emulator. Coverage tests
`test/app/route_page_coverage_test.dart` + `test/app/route_page_builder_test.dart`
pin the convention against the live route tree. Broader upgrade work is not
implicitly resumed. The November 4 plain/non-sticky arrow preference has since been superseded
by the approved November 13 sticky-header plan above; the arrow stays plain.


## Account deletion preview — 2026-11-09

Deletion screens now match beigeapp `2f8cdab`. User explicitly requires UI-only:
no deletion APIs, session clearing or deletion analytics. Legacy notifier actions
are inert with TODO integration comments. Do not restore live calls without a new
request. See phase4/task_07_groupC_delete_account.md for verification status.


## CP deletion functional audit — 2026-11-17

The user authorized comparing beigeapp deletion with CP and fixing CP defects.
The current working tree is API-bound; older preview-only instructions are
historical. The repository now relies on canonical creative identity headers,
OTP completion waits for the explicit CTA, and RetryInterceptor honors skipRetry.
Logout clears in-memory deletion/account-status state while retaining the receipt
until success-screen exit. Typed backend rejections preserve readable messages.
See task 4.07 for the audit and regression coverage. Full analysis passes; runtime
tests remain unverified because this sandbox denies Flutter's localhost test
server socket. Existing unrelated work and beigeapp source were preserved.


2026-11-17 commit verification: full-project `flutter analyze --no-pub` passes;
focused deletion widget/repository, session expiry and router tests pass 59/59.
This supersedes the earlier sandbox-blocked test result. Native visual/live API
checks and remaining Figma layout/copy differences are still pending.

## Notification regression tests — 2026-11-30

Canonical checklist: `docs/NOTIFICATION_ANDROID_TEST_CASES.md`. Notification
payload, service callback and router tests now run under
`flutter test test/core/notifications`; Android entry point is
`integration_test/notification_routing_test.dart` with the dev flavor/JBR 21.
The service's `forTesting` constructor supplies Firebase/local-notification
mocks and event streams, skipping only native background-handler registration.
Production initialization retains its native registration and streams.
Device-harness success must not be reported as live FCM/process-death success;
real tray-delivery cases require an authenticated dev app and authorized sender.

Profile push classification now precedes file matching: `profile` contains
`file`, and the former ordering incorrectly opened Files. Regression tests cover
plain profile and profile/account update events.
