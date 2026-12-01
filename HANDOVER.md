# FYP2 report and verification handover

The submission file is **Local_Life_Service_Assistant_FYP2_Chapters_5_and_6_Template_Final.docx** in the workspace output/docx directory. The matching PDF has **111 pages**. Only Chapters 5 and 6, References and Appendices A and B belong to the report. The evidence is embedded in the Word file. The PDF and this handover support review.

## Report checks

| Section | Words |
|---|---|
| Chapter 5 | 14832 |
| Chapter 6 | 3757 |
| References | 284 |
| Appendix A | 5838 |
| Appendix B | 445 |

Counts include headings, captions, table cells and listings. They exclude repeating headers and footers. Word export preserved selectable text. The page count is from the exported PDF. All pages were rasterised for layout inspection. The document uses the supplied template, A4 with 2.54 cm margins, three heading levels, numbered captions and repeating table headers. Unnumbered Heading 3 module names preserve the requested module order without a fourth numbering level.

The document audit checked 94 numbered exhibits (28 tables, 58 figures, 8 listings), 122 unique test IDs, and 17 reference entries. Each ID was defined once and cited. Each exhibit has a preceding reference. The audit checked fonts, body spacing, margins, caption placement, row splitting, header and footer text and prohibited prose. Code punctuation is retained inside verbatim listings. Publication years and retrieval dates are retained in references. The statistics are counts of document elements, not independent tests. Legacy Katalon and device evidence is identified separately from fresh fixture and database runs.

## Changes on the report branch

Branch: report/supervisor-template-governance. The baseline includes D-01 to D-07. The changes for D-08 to D-11 are listed below.

- supabase/migrations/20261201044035_fyp2_governance_attachment_visibility.sql routes the relevant public administrative commands to the canonical decision procedure, retains other dispatcher branches and adds restrictive private-bucket read policies. D-08, D-09 and D-11 passed under this migration in hosted transactions ending in ROLLBACK.
- supabase/tests/customer_activity_regression.sql now checks the actual event identifier, owner, title and message for a default-address change. The event existed. D-10 was a mismatch in the test expectation.
- supabase/tests/chat_photo_regression.sql adds the positive owner read for a staged file alongside the sender/recipient checks.
- supabase/tests/admin_decision_reason_regression.sql exercises a nine-character reason on the public account decision route and checks the specific rejection.
- docs/report-evidence/ contains redacted fixture screens and the four results screenshots rendered from the saved PostgreSQL checks. The report itself and the author’s other Word files remain outside the Git repository.

## Execution record

| Command or operation | Observed result |
|---|---|
| flutter test --no-pub | 272 passed in the Flutter runner. |
| python tool/check_localization.py | 1,366 bilingual entries and literal UI keys validated. |
| php -d extension_dir=<installed PHP extension directory> admin/tests/run.php | 69 passed; zero failed. The local PHP runtime was used. |
| node --test admin/tests/analytics_chart.test.cjs | 5 passed; shared website component. |
| node --experimental-strip-types --test supabase/tests/*.test.mjs | 139 Edge handler checks passed. |
| node --test supabase/tests/*.test.cjs | 94 local PostgreSQL checks passed. |
| python ../tmp/submission/http.py from the repository (PHP and Edge fixtures, Newman, provided FYP2_Internal_HTTP collection) | 38 requests; 60 assertions; zero failures. 14 administrative and 24 customer requests. |
| Katalon Runtime Engine -runMode=console, LocalLife_FYP2_Testing, TS_Admin_Local_Regression | Exit 2 during licence activation. No licensed fresh Katalon result. Existing browser and Android observations were retained. |
| Authenticated SQL connector: admin, chat photo, support photo and activity transactions with migration and ROLLBACK | 106, 18, 33 and 18 checks respectively. Each number belongs to its own fixture family. |
| admin_decision_reason_regression.sql appended after admin_regression.sql with ROLLBACK | The named nine-character reason check returned 1 matching passed assertion. |
| Hosted invitations, suspension, refund and first-activation transactions | 137, 131, 134 and 5 respectively. The fixtures overlap. |
| Standalone hosted SQL for customer activity, AI history, deletion integration, Explore, visual agent and mobile recovery | Six scripts completed with rollback. No independent assertion total assigned. |
| Cumulative policy index, analytics, and customer authentication scripts | 112, 138 and 164 checks respectively. These are cumulative counts, not additional independent assertions. |
| Cumulative customer modules / FPX / isolation / account UX / chat / AI / features / delivery scripts | Stopped on the shared provider booking fixture. Starting an unpaid service returned SQLSTATE 42501 (Booking not found) instead of the expected P0001 business error. The dependent sequence has no full pass. The provider-owned procedure and test were left intact. |
| Headless Playwright administrative fixture capture | Provider, review, user and shared category forms were captured. Fixture screenshots were inspected for email-like text before inclusion. |
| Python report generation, structural audit, Word ExportAsFixedFormat and PDF rendering | Passed; the page and word counts are listed above. Source checks, proof JSON, local execution logs and page contact sheets are in the workspace tmp/rebuild directory. |

## Device and performance evidence

The Android fixture APK was built from tool/report_fixture.dart, installed on the read-only emulator and exercised over adb. A mounted review, the first-return booking restriction and a populated catalogue were captured. The UIAutomator catalogue-open samples include instrumentation overhead. They are not end-to-end network search measurements. The Flutter fixture was built with flutter build apk --debug --no-pub -t tool/report_fixture.dart and installed with adb install -r. Five catalogue-open observations are retained in fresh-device-measurement.json. The Android gfxinfo renderer returned zero frames for this Flutter surface. SurfaceFlinger timestats during a separate eight-swipe test recorded 79 application frames and averageFPS 12.480. This was a synthetic catalogue scroll. The report gives the target verdict only. No improved performance verdict was inferred from this fixture.

## Hosted deployment and remaining boundaries

The repository worktree did not have a linked Supabase CLI project and the documented CLI access credentials were unavailable. The connected SQL tool supported rollback verification. No hosted migration, function deployment, payment, refund or customer email was issued. A repository migration file alone does not close an issue in the persistent environment.

Use the normal linked project deployment workflow to review pending migrations and apply the governance and attachment migration, including its repository prerequisites. Check supabase migration list before applying anything. Under the baseline, category icon keys, directory availability and technician push are defined by 20261130000100_category_icon_keys.sql, 20261130000200_directory_availability.sql and 20261130000300_technician_push.sql. Determine whether these versions are already installed. Repeat the public-admin, staged/sent attachment and short-reason cases with ordinary authenticated test identities after persistent deployment.

The aggregate provider booking fixture requires its owner to reconcile which identity is authorised to perform the pre-payment transition. The Katalon projects need a licensed runtime for a fresh replay. Search and scroll targets remain unmet in the tested environment; native iOS and technician phone delivery were outside the recorded observations.

## Evidence inventory

| Repository evidence file | Report figure |
|---|---|
| docs\report-evidence\fig-5-20-admin-governance.png | Figure 5.20 |
| docs\report-evidence\fig-5-21-chat-photo.png | Figure 5.21 |
| docs\report-evidence\fig-5-22-support-photo.png | Figure 5.22 |
| docs\report-evidence\fig-5-23-address-event.png | Figure 5.23 |
| docs\report-evidence\fig-5-5-provider-verification-fixture.png | Figure 5.5 |
| docs\report-evidence\fig-5-6-review-moderation-fixture.png | Figure 5.6 |
| docs\report-evidence\fig-5-25-users-governance-fixture.png | Figure 5.25 |
| docs\report-evidence\fig-5-30-category-icon-fixture.png | Figure 5.30 |
| docs\report-evidence\fig-5-31-device-review-fixture.png | Figure 5.31 |
| docs\report-evidence\fig-5-32-device-booking-fixture.png | Figure 5.32 |
| docs\report-evidence\fig-5-33-device-search-fixture.png | Figure 5.33 |

All three drafts were inspected, including their embedded media. The longer drafts share substantial duplicate material. Existing administrative and Android evidence was reused where the pictured state matched the claim. The appendix restores supporting support, invitation, identity, sandbox and authenticated-read material. Images showing superseded defects, timing logs, historical runner summaries or teammate-only charts and payout/report workflows were omitted. A figure about a fixture screen is labelled as context rather than proof of a database permission.

## Requirements

| Requirement | Module | Verdict | Evidence |
|---|---|---|---|
| FR-01 | Admin authentication | Pass | FT-01: invitation activation and MFA challenge. |
| FR-02 | User management | Partial | FT-02 and IT-04 passed with the governance migration in rollback. Persistent application is pending. |
| FR-03 | Provider verification | Partial | FT-03 and FT-04 passed with the governance migration in rollback. Persistent application is pending. |
| FR-04 | Customer authentication | Pass | KS-27 through KS-31 and the customer recovery handler cover sign-in, signup and recovery. |
| FR-05 | Customer profile | Pass | KS-33 and KS-40 cover the saved address and default selection. The Flutter suite exercised profile preferences. |
| FR-06 | Service browsing | Pass | ST-02 and IT-02: service search, selection and ranked directory. Performance is assessed in Table 6.1. |
| FR-07 | Booking | Pass | FT-07 and ST-01: server guard, visible countdown and booking lifecycle. |
| FR-08 | Payment | Pass | IT-03 and ST-01: verified sandbox payment, repeat receipt read and checkout eligibility. |
| FR-09 | Review and rating | Partial | FT-05 verified moderation in rollback; FT-06 verified customer review eligibility and list refresh. |
| FR-10 | Notification | Partial | UT-04, IT-05 and ST-04: booking phone alert observed; the two technician alerts lack handset confirmation. |
| FR-11 | AI recommendation | Partial | IT-02: availability and rating ordering passed; no distance or urgency weight. |
| FR-12 | AI chatbot | Pass | IT-07 and ST-05: application-scoped replies, bounded tools and fallback fixtures. |

## Objectives in Chapter 1

| Objective in Chapter 1 | Verdict | Evidence and justification |
|---|---|---|
| Research 1. To design a centralised mobile platform that allows customers to browse verified local service providers by category, location, price, and rating. | Partially achieved | ST-02: discovery reached the correct booking form. Search responsiveness missed its target. |
| Research 2. To implement secure customer authentication, profile management, saved addresses, and book history features. | Achieved | Customer registration, profile, saved address and booking records are represented in the mobile workflows. |
| Research 3. To provide an admin governance mechanism for role-based access, user management, and service provider verification. | Partially achieved | FT-01 to FT-04 passed with the migration in the hosted rollback configuration. The permanent administrative route still needs alignment. |
| Research 4. To develop a structured booking flow that supports service selection, date and time selection, confirmation, cancellation, and service status tracking. | Achieved | ST-01 and FT-07: the booking lifecycle and first-return restriction were exercised. |
| Research 5. To integrate secure payment workflow support using FPX or e-wallet sandbox APIs, together with payment confirmation and receipt generation. | Achieved | IT-03 and ST-01: the booking, successful payment and sandbox receipt agreed. |
| Research 6. To implement a review and rating mechanism that allows only verified complete bookings to generate public feedback. | Achieved | FT-06 and the review eligibility checks linked customer feedback to an eligible completed booking. The separate moderation deployment condition is identified under governance. |
| Research 7. To design an AI recommendation module that ranks suitable providers based on distance, rating, availability, service category, and urgency. | Partially achieved | IT-02: available providers outranked unavailable providers. Distance and urgency remain outside the rule. |
| Research 8. To implement an AI chatbot module that answers basic FAQ questions and suggests service categories for user-described problems. | Partially achieved | ST-05: the assistant answered an in-scope question and declined unrelated prompts. Category suggestion accuracy across a labelled set was not measured. |
| Technical 1. To use Flutter and Dart to produce a cross-platform mobile application prototype for Android and iOS-compatible design. | Partially achieved | ST-06: the recorded layouts passed. No native iOS outcome was measured. |
| Technical 2. To develop a secure, web-based administrative dashboard using PHP for user and provider management. | Partially achieved | IT-06 and FT-02 to FT-04 passed against the public dispatcher under the migration. Persistent alignment remains outstanding. |
| Technical 3. To design a backend database schema that supports users, roles, providers, services, bookings, payments, reviews, notifications, and AI request records. | Achieved | The database procedures persisted account decisions, booking records, payments and moderated reviews in the tested schema. |
| Technical 4. To apply secure authentication, role-based access control, encrypted communication, and input validation based on mobile application security principles. | Partially achieved | FT-01, FT-04 and IT-11 passed under the tested configuration. The restrictive attachment policies require permanent application. |
| Technical 5. To use API-based integration for geolocation, payment sandbox processing, notifications, and AI service requests. | Partially achieved | The Postman geocoding cases, ST-01, ST-04 and IT-07 cover separate interfaces. Technician alerts have queue evidence but lack handset confirmation. |
| Technical 6. To prepare requirements and design documentation that can support implementation, testing, and future maintenance. | Achieved | The module descriptions, case procedures, requirement matrix and appendix link the design to repeatable checks, independently of the service-integration results. |

## Test identifiers

FT-01, FT-02, FT-03, FT-04, FT-05, FT-06, FT-07, FT-08, FT-09, FT-10, FT-11, FT-12, FT-13, FT-14, FT-15, FT-16, FT-17, FT-18, FT-19, FT-20, IT-01, IT-02, IT-03, IT-04, IT-05, IT-06, IT-07, IT-08, IT-09, IT-10, IT-11, IT-12, KS-01, KS-02, KS-03, KS-04, KS-05, KS-06, KS-07, KS-08, KS-09, KS-10, KS-11, KS-12, KS-13, KS-14, KS-17, KS-18, KS-19, KS-25, KS-26, KS-27, KS-28, KS-29, KS-30, KS-31, KS-32, KS-33, KS-34, KS-35, KS-36, KS-37, KS-38, KS-39, KS-40, KS-41, PM-01, PM-02, PM-03, PM-04, PM-05, PM-06, PM-07, PM-08, PM-09, PM-10, PM-11, PM-12, PM-13, PM-14, PM-15, PM-16, PM-17, PM-18, PM-19, PM-20, PM-21, PM-22, PM-23, PM-24, PM-25, PM-26, PM-27, PM-28, PM-29, PM-30, PM-31, PM-32, PM-33, PM-34, PM-35, PM-36, PM-37, PM-38, ST-01, ST-02, ST-03, ST-04, ST-05, ST-06, ST-07, ST-08, ST-09, UT-01, UT-02, UT-03, UT-04, UT-05, UT-06, UT-07, UT-08, UT-09

## File identification

| File | SHA-256 |
|---|---|
| Local_Life_Service_Assistant_FYP2_Chapters_5_and_6_Template_Final.docx | de7c3a1cb2b835a96a0e7a3aa898af950cb30c4a382f33f04e5f284e461bda8e |
| Local_Life_Service_Assistant_FYP2_Chapters_5_and_6_Template_Final.pdf | 5a212776d8d23580562b89463056b82b5a7105da4a3bf7994367f8b2907d4b83 |
