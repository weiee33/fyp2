# FYP2 verification handover

The chapters, references, assertion register and screenshots for submission are embedded in Local_Life_Service_Assistant_FYP2_Chapters_5_and_6_Submission.docx. The DOCX is in the author’s local output/docx folder. This handover accompanies the implementation branch. It is not part of the academic submission.

## Source and change inventory

Branch: report/verification-and-defect-fixes. Base: 27c264b. Commits below identify the implementation, test changes and evidence.

- d14198c Align category icon choices, persistence and mobile rendering
- d4d4cf2 Prefer providers with bookable appointments in the directory
- 3236dfa Queue and localise technician dispatch and arrival alerts
- 635d793 Verify localised delivery copy for the two technician events
- d48e9c4 Refresh mounted review lists after a successful submission
- de63d24 Invalidate provider booking controls on confirmed cancellation
- c0e6c06 Build service results on demand and bound avatar decoding
- 2340f36 Exercise governance transitions and isolate the FPX cooldown fixture
- 22af2fa Test email reuse on each side of the deletion restriction
- f633d37 Capture fixture-backed Android and web evidence for Chapter 5

Changed paths, relative to the repository root:

- admin/public/index.php
- admin/src/CategoryIcons.php
- admin/tests/run.php
- admin/views/detail.php
- docs/report-evidence/fig-5-20-users-governance.png
- docs/report-evidence/fig-5-25-category-icon.png
- docs/report-evidence/fig-5-26-device-review.png
- docs/report-evidence/fig-5-27-device-booking.png
- docs/report-evidence/fig-5-28-device-search.png
- docs/report-evidence/fig-5-29-rank-check.png
- docs/report-evidence/fig-5-30-delivery-check.png
- docs/report-evidence/fig-5-5-provider-verification.png
- docs/report-evidence/fig-5-6-review-moderation.png
- lib/Customer/screens/browsing/customer_provider_detail_screen.dart
- lib/Customer/screens/browsing/customer_service_list_screen.dart
- lib/Customer/screens/home/customer_home_screen.dart
- lib/Customer/screens/review/customer_my_reviews_screen.dart
- lib/Customer/services/customer_home_service.dart
- lib/Customer/services/customer_review_service.dart
- lib/Customer/services/customer_transaction_service.dart
- supabase/functions/_shared/delivery.ts
- supabase/migrations/20261130000100_category_icon_keys.sql
- supabase/migrations/20261130000200_directory_availability.sql
- supabase/migrations/20261130000300_technician_push.sql
- supabase/tests/admin_regression.sql
- supabase/tests/customer_account_ux_regression.sql
- supabase/tests/customer_delivery_edge.test.mjs
- supabase/tests/customer_delivery_regression.sql
- supabase/tests/customer_explore_preferences.test.cjs
- supabase/tests/customer_fpx_regression.sql
- test/customer_cooldown_display_test.dart
- test/customer_review_refresh_test.dart
- tool/report_fixture.dart
- HANDOVER.md

## Defects and proof

| ID | Change | Verification and boundary |
|---|---|---|
| D-01 | A shared PHP option list drives form choices and validation. Legacy identifiers remain readable. The mobile catalogue consumes the stored icon and the SQL writer accepts the keys. The migration also supplies the colour column expected by the writer. | PHP form submissions covered all eleven offered choices and an unsupported value. All eleven valid choices persisted through the transaction-local repository procedure. Figure 5.25 is the actual fixture website. |
| D-02 | The directory checks whether an appointment exists within the service window, then uses rating and stable tie-breaks. | Real PostgreSQL fixture using PGlite: four stars and thirty appointments ranked above five stars and no appointment. Figure 5.29 is an extract of this runner output. |
| D-02b | Optional proximity scoring and explanation chips were omitted. | Distance is not a weighted factor. A customer-coordinate contract, handling of absent coordinates, translations and result rendering would expand the ranking change. |
| D-03 | The review service signals successful submission. A mounted tab starts its replacement fetch and uses a synchronous setState callback. | One dedicated Flutter regression passed. The fixture APK showed the newly submitted comment on the open tab (Figure 5.26). |
| D-04 | Dispatch and arrival create queued alerts. Both titles get distinct localised text. | The rollback fixture enqueued one job per event. The delivery suite passed. Figure 5.30 is an extract of the text assertion. Receipt on a real handset was not verified for these two events. |
| D-05 | Duplicate pending search submissions are coalesced. | The functioning catalogue rendered on the emulator (Figure 5.28). Hosted search speed after this change is unmeasured. |
| D-06 | Result cards build on demand and avatar decoding uses display width. | The fixture catalogue rendered and scrolled. SurfaceFlinger measured 11.323 FPS for the app surface over four swipes. This was the results screen, not a fresh hosted Explore benchmark. |
| D-07 | A successful cancellation invalidates provider details and fetches the server-relative restriction. | The covering-route widget test passed on the first return. Figure 5.27 shows the disabled action on the emulator with fixture data. |

## Commands and observations

Commands are recorded by execution family. Bracketed paths below denote local tool locations. Equivalent repetitions are grouped. The HTTP test harness and emulator control scripts are preserved in the author’s workspace under tmp/submission. Secrets, raw traffic and account identifiers are excluded.

| Command or runner | Observed result |
|---|---|
| flutter pub get --offline | Restored the project dependencies. |
| flutter test --no-pub; separate machine-reporter invocation | 272 passed. Only successful visible test completions count in the appendix. |
| flutter test --no-pub test/customer_review_refresh_test.dart; flutter test --no-pub test/customer_cooldown_display_test.dart | 1 and 4 passed. The latter includes the first return, countdown, email-date formatting and layout. |
| flutter test --platform chrome --no-pub test/customer_recovery_web_test.dart | 3 passed. The test browser initially stalled on the SDK CanvasKit route. tmp/submission/canvaskit.mjs supplied the installed SDK assets locally to the isolated test browser. A browser termination warning followed the three passing assertions. |
| python tool/check_localization.py | 1,366 bilingual entries and literal keys validated. |
| [php.exe] -d extension_dir=[absolute ext folder] admin/tests/run.php | 69 passed. An initial incorrect extension directory caused failures before the correct runtime configuration was used. |
| node --test admin/tests/analytics_chart.test.cjs | 5 passed. Shared component. |
| node --experimental-strip-types --test [supabase/tests/*.test.mjs] | 139 passed. The dedicated delivery edge invocation passed 14. |
| node --test [supabase/tests/*.test.cjs] | 94 passed, including parent cases. The focused directory test contributed 7 runner entries. PGlite was available through NODE_PATH. |
| python ../tmp/submission/http.py from the worktree; Newman run of FYP2_Internal_HTTP.postman_collection.json with --ignore-redirects and JSON reporter | 38 requests, 60 passed assertions, zero failures. The first attempt followed redirects and passed 52 of 60. Only the temporary collection copy used the local server addresses. |
| python ../tmp/submission/web.py with the local PHP fixture and headless Edge | Four actual administrator detail views captured. Account-identifying control contents were masked. |
| Katalon Runtime Engine, project LocalLife_FYP2_Testing, suite TS_Admin_Local_Regression | Exit 2 at CLI licence activation. There was no authenticated runtime licence for a fresh run. The Android project LocalLife_Customer_Device_Testing was located. No new result from either project is claimed. |
| flutter build apk --debug --no-pub; adb install -r; adb shell am start | Normal APK built and installed. The initial cold application launch timed out. |
| dart format and flutter analyze --no-pub on the fixture entry point; flutter build apk --debug --no-pub -t tool/report_fixture.dart | Static analysis passed. The fixture was built before moving it from the worktree root into tool/. The production widgets and services received synthetic dependencies. |
| adb shell uiautomator dump, adb shell input, adb exec-out screencap -p | Three validated device screenshots. Android initially displayed a system-process responsiveness dialog. It was dismissed. The booking label included a countdown rather than the text assumed by the first locator. The actual button had enabled=false. |
| adb shell dumpsys gfxinfo followed by SurfaceFlinger --timestats | gfxinfo counted no app frames. SurfaceFlinger counted 35 app-surface frames at 11.323 FPS. Five fixture route-to-observation times including UI automation were 8.218, 6.196, 5.985, 6.246 and 6.091 seconds. These do not isolate hosted search latency. |
| flutter build apk --debug --no-pub -t lib/main.dart; adb install -r; adb emu kill | Restored the normal APK and closed the test emulator. |
| python tmp/submission/build_report.py using the document runtime; python tmp/submission/audit.py | Generated the local DOCX and checked case IDs, captions and cross-references. |

## Database execution

Every hosted write ran inside a transaction ending in ROLLBACK or in a transaction aborted by a failing assertion. No migrations, Edge Functions, payments, messages or configuration changes were deployed. Development SQL included the repository versions of the category, availability and notification migrations. The combined administrative suites used a transaction-local binding to the reviewed repository public.admin_mutate implementation; the installed public dispatcher differed.

| Fixture group | Result |
|---|---|
| Administrative governance | 106 assertions passed with the repository entry point, including current credential verification and return to Pending. The direct installed entry point failed at an audit identity or action boundary. |
| Invitations, suspension, refund; separate first activation | 137, 131 and 134 overlapping assertions respectively. First activation passed 5. |
| Through customer FPX | 205 cumulative assertions. An independent late-payment fixture now starts after its own rebooking restriction. |
| Through isolation, account UX and chat | 260 cumulative assertions. Immediate registration for a deleted email is now expected to fail. Only the named synthetic fixture deadline is advanced to check the permitted registration afterwards. |
| AI, features and delivery extensions | 291, 277 and 275 cumulative assertions respectively in separate rollback transactions. The AI and feature scenarios required advancing the existing fixture service cooldown after the shared cancellation. |
| Standalone SQL | Agent history, deletion integration, Explore, visual agent and mobile recovery completed in rollback transactions. No separate assertion totals were recorded for these executions. |
| Focused storage and queue readback | The repository writer stored all eleven category icon choices. Technician dispatch and arrival each enqueued one device alert. |
| Executions that did not pass | The installed activity dispatcher reported an unknown user_status action. Separate storage assertions failed for administrator access to an unsubmitted support photo and recipient access to an unsent chat photo. A customer activity assertion expecting an address-change event also failed. A combined chain stops at the first failed assertion. No subsequent assertion was inferred to have passed. |

Manual deployment, after reviewing the shared database and the open access-control findings:

1. Compare the installed public administrator dispatcher and repository function, particularly audit actor identity and action mapping. Review the two attachment visibility policies with the project owner. Resolve the access and activity findings before representing the hosted workflow as fully verified.
2. Apply the three reviewed migration files in filename order: 20261130000100_category_icon_keys.sql, 20261130000200_directory_availability.sql, 20261130000300_technician_push.sql. Inspect the linked project and its pending migration list first.
3. Deploy customer-delivery to pick up the message mapping in _shared/delivery.ts. Recheck a synthetic dispatch and arrival with a consenting test phone. None of the current changes requires deploying admin-refund or fpx-webhook.
4. For fresh Katalon evidence, use an activated Studio session or licensed Runtime Engine on both projects. A physical Android search and scrolling run and an authenticated hosted Explore measurement remain outstanding.

## Report integrity and verdicts

The audit found 89 distinct UT/IT/FT/ST/PM/KS IDs. Undefined references: 0. Defined but uncited IDs: 0. It also checked 88 table/figure captions, including Appendix B, with 0 missing or late first references. The 13 module descriptions each contain 120–220 words. Chapter 6 records all 12 FRs and all 14 objectives.

| Requirement | Module | Verdict | Evidence |
|---|---|---|---|
| FR-01 | Admin authentication | Pass | FT-01: invitation activation and MFA challenge. |
| FR-02 | User management | Partial | FT-02 and IT-04: decisions passed on the repository procedure. Hosted dispatch differs. |
| FR-03 | Provider verification | Partial | FT-03 and FT-04: credential and status transitions passed under the repository entry point. |
| FR-04 | Customer authentication | Pass | KS-27 to KS-31 cover entry, signup and recovery. The separate browser recovery suite passed. |
| FR-05 | Customer profile | Pass | KS-33 and KS-40 cover the saved address and default selection. The Flutter suite exercised profile preferences. |
| FR-06 | Service browsing | Pass | ST-02 and IT-02: service search, selection and ranked directory. Performance is assessed in Table 6.1. |
| FR-07 | Booking | Pass | FT-07 and ST-01: server guard, visible countdown and booking lifecycle. |
| FR-08 | Payment | Pass | IT-03 and ST-01: verified sandbox payment, repeat receipt read and checkout eligibility. |
| FR-09 | Review and rating | Pass | FT-05 and FT-06: visible aggregates, eligibility and list refresh under the tested procedures. |
| FR-10 | Notification | Partial | UT-04, IT-05 and ST-04: booking phone alert observed; the two technician alerts lack handset confirmation. |
| FR-11 | AI recommendation | Partial | IT-02: availability and rating ordering passed; no distance or urgency weight. |
| FR-12 | AI chatbot | Pass | IT-07 and ST-05: application-scoped replies, bounded tools and fallback fixtures. |

| Chapter 1 objective | Verdict | Evidence |
|---|---|---|
| Research 1. To design a centralized mobile platform that allows customers to browse verified local service providers by category, location, price, and rating. | Partially achieved | ST-02: discovery reached the correct booking form. Search responsiveness missed its target. |
| Research 2. To implement secure customer authentication, profile management, saved addresses, and book history features. | Achieved | Customer registration, profile, saved address and booking records are represented in the mobile workflows. |
| Research 3. To provide an admin governance mechanism for role-based access, user management, and service provider verification. | Partially achieved | FT-01 to FT-04: repository governance passed. The hosted public dispatcher differs. |
| Research 4. To develop a structured booking flow that supports service selection, date and time selection, confirmation, cancellation, and service status tracking. | Achieved | ST-01 and FT-07: the booking lifecycle and first-return restriction were exercised. |
| Research 5. To integrate secure payment workflow support using FPX or e-wallet sandbox APIs, together with payment confirmation and receipt generation. | Achieved | IT-03 and ST-01: the booking, successful payment and sandbox receipt agreed. |
| Research 6. To implement a review and rating mechanism that allows only verified complete bookings to generate public feedback. | Achieved | FT-05 and FT-06: only an eligible booking can be reviewed. The submitted comment appeared on the mounted tab. |
| Research 7. To design an AI recommendation module that ranks suitable providers based on distance, rating, availability, service category, and urgency. | Partially achieved | IT-02: available providers outranked unavailable providers. Distance and urgency remain outside the rule. |
| Research 8. To implement an AI chatbot module that answers basic FAQ questions and suggests service categories for user-described problems. | Partially achieved | ST-05: the assistant answered an in-scope question and declined unrelated prompts. Category suggestion accuracy across a labelled set was not measured. |
| Technical 1. To use Flutter and Dart to produce a cross-platform mobile application prototype for Android and iOS-compatible design. | Partially achieved | ST-06: the recorded layouts passed. No native iOS outcome was measured. |
| Technical 2. To develop a secure, web-based administrative dashboard using PHP for user and provider management. | Partially achieved | IT-06: repository decisions passed but the installed administrator entry point produced a different outcome. |
| Technical 3. To design a backend database schema that supports users, roles, providers, services, bookings, payments, reviews, notifications, and AI request records. | Achieved | The database procedures persisted account decisions, booking records, payments and moderated reviews in the tested schema. |
| Technical 4. To apply secure authentication, role-based access control, encrypted communication, and input validation based on mobile application security principles. | Partially achieved | FT-01 and FT-04 passed; the support-photo read assertion failed. |
| Technical 5. To use API-based integration for geolocation, payment sandbox processing, notifications, and AI service requests. | Partially achieved | The Postman geocoding cases, ST-01, ST-04 and IT-07 cover separate interfaces. Technician alerts have queue evidence but lack handset confirmation. |
| Technical 6. To prepare requirements and design documentation that can support implementation, testing, and future maintenance. | Achieved | The module descriptions, case procedures, requirement matrix and appendix link the design to repeatable checks, independently of the service-integration results. |

## Files for the author

- Word document SHA-256: a6a348546bb020aa9221d12d54fa693906abc4ccf30319e7dd489bc69fe54a17.
- Nine new PNGs in docs/report-evidence are embedded in the Word file. The administrative and device images show fixture data. Figures 5.29 and 5.30 are screenshot extracts of actual test-runner output. The report also contains the retained interface evidence.
- The original Scope Revision DOCX was kept separately. The report may be combined with Chapters 1–4 locally.

## Final document verification

Word paginated the continuous chapters and appendices into 72 pages. All pages were rendered through Word’s page image interface and visually inspected. The submission file passed ZIP integrity and cross-reference checks. All nine evidence PNGs matched embedded images byte for byte. The screenshot privacy pass masked 19 email-like lines in 15 embedded pictures.
