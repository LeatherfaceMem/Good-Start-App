# Good Start V8 mock examination

## Format and scoring

The custom Good Start examination builds exactly 20 positions once a complete verified pool is available. Positions 1–3 are unique psychological questions. At positions 4–19, 16 unique driving-theory questions come from one randomly chosen, full 20-question numbered set with at least 16 eligible questions. First aid occupies position 20. The current internal bank has 50 eligible source sets. The generator never combines theory questions from different sets.

The app evaluates the psychological stage when the user submits it. All three answers must be correct to unlock question 4. A failed stage ends the attempt at that stage and keeps the complete planned sequence in the record. Accepted screening answers are locked. The timer uses a saved 30-minute deadline. The custom passing score is all 3 psychological answers and at least 16 of the 17 knowledge answers, preserving a minimum 90% knowledge threshold. The result shows the stage outcome, theory total, first-aid answer, counts, time, and review. A completed attempt lives in the existing SQLite history. The saved exam snapshot includes ordered IDs, selected source set, license category, bank version, index, answers and deadline.

The visible categories are A, AM, A1, B, B1, C and C1. They share the Armenian A/B/C bank. The category choice is saved separately from older settings and defaults to B until selected. Existing D/T records remain in storage. [Government Decision No. 385-N, Annex 1 §§14–20](https://www.arlis.am/hy/acts/227433) · [Ministry publication on the shared vehicle groups](https://mia.gov.am/2026/10/02/varord/)

## Topics and first aid

Topics now has two cards. The numbered practice catalog still contains the original 1,050 questions in the same sets.

| Topic | Available questions | Images |
| --- | ---: | ---: |
| Psychological Questions | 0 | 0 |
| First Aid Questions | 49 | 0 |

The First Aid topic reuses Group 10, questions 1–32 and 35–51. The review checked the existing SQLite records against all 51 printed keys across nine PDF pages. Questions 33 and 34 on page 6 ask about probable injury patterns in pedestrian collisions. They remain in numbered practice. The first-aid selection includes response-scene safety and casualty assessment. The original Armenian wording, option order and keys remain unchanged. [Official Group 10 Armenian PDF](https://roadpolice.am/exam/abc/hy/10.pdf?v=1793943086)

## Psychological research

| Source | Finding and reuse status |
| --- | --- |
| [ARLIS, Government Decision No. 385-N](https://www.arlis.am/hy/acts/227433) | The state procedure specifies three psychological questions and requires all three to be correct before the separate 20-question knowledge stage. The text requires publication of the knowledge bank and does not specify color plates for screening. |
| [Road Police index](https://roadpolice.am/hy/viv-exam) | The public Armenian A/B/C materials are the ten knowledge PDFs. No separately identified official psychological question bank or color-vision plates were found there. |
| [bibip Group 11](https://bibip.am/hy/practice/11) and [publisher’s explanation](https://bibip.am/hy/blog/color-perception-test-explained) | Third-party color-image practice. The publisher distinguishes its exercises from official items and states that its rights are reserved. App redistribution permission was not established. |
| [varord.am](https://varord.am/) and [published agreement](https://www.varord.am/հրապարակային-պայմանագիր?tmpl=component) | The linked psychological examples contain nine image prompts presented as similar examples. The provider’s published terms describe access to its own service. App redistribution permission and official provenance were not established. |

Zero third-party questions and images were imported. The app explains the missing content and keeps the existing knowledge practice accessible offline. The complete mock exam remains unavailable for new attempts until at least three authorized, verified items are installed. No claim about medical diagnosis or the undisclosed content of the state test is made.

## Build and deployment

The internal Android debug APK is `build/app/outputs/flutter-apk/app-review-debug.apk`. It uses the existing application ID `am.goodstart.good_start` and the Android Debug signing certificate. Package inspection verified the 1,050-question internal bank and both bundled feedback sounds. The Galaxy A54 was detected over Wireless Debugging and the APK installed in place. The original app launched and SQLite checksums for existing state matched before and after deployment.

Dependency resolution, static analysis, and 13 local Flutter tests passed. The physical integration scenarios distinguish the actual content-unavailable screen from an isolated exam test using synthetic inputs. These inputs are defined only in the QA test runner. The app remains a shared Flutter project. iOS compilation and hardware verification require macOS and Xcode.

### Galaxy A54 integration results

- The numbered catalog opened all 53 sets with Dart HTTP requests blocked. The test completed a practice set, checked bookmarks and results, and verified resume, restart, cancellation, and SQLite recovery.
- The two-topic check verified all seven selector choices, the Armenian examination heading, the real unavailable state, and all 49 First Aid questions in original source order.
- The isolated mock attempt exercised 20 unique IDs, one source theory set, first aid last, screening failure, screening success, a fresh random draw, and the same order, position and deadline after SQLite reopening.
- The diagram checks verified fullscreen zoom and the running exam timer. The initial device run was interrupted by the lock screen. The topics assertion was rerun after updating the test to scroll down to the unavailable card.
- The native audio test passed on the A54. It verified both answer clips in practice, silence during the exam, and the saved sound preference after reopening SQLite. All five device scenarios passed across the final checks.
