# Good Start numbered practice and screening audit

## Questions and test catalog

| Check | Result |
| --- | ---: |
| Verified Armenian A/B/C source questions | 1,050 |
| Full tests of 20 questions | 52 |
| Questions in Test 53 | 10 |
| Source questions assigned to a test | 1,050 |
| Missing or duplicated source IDs | 0 |
| Illustrated questions and distinct packaged diagrams | 715 and 706 |

The app orders the existing questions by PDF group and source question number. Test 8 crosses the first boundary between Group 1, question 147, and Group 2, question 1. Each generated test has an ID composed of bank version, category and test number. Question IDs, text, keys, diagrams and source links remain attached to their original records. Catalog rings show answered progress for an unfinished attempt and the latest score for a submitted attempt. Numbered sets are practice sets. Topics and the separate timed examination retain their existing behavior.

Each unfinished numbered test has its own SQLite row. Resume restores its original version, question positions, answers and feedback. Start over replaces that test's draft while preserving other drafts, scores and bookmarks. Cancel leaves the stored draft as it was. The transaction for submitting a numbered test saves its score and removes its draft together. Older full-group attempts remain available through Home, and drafts from older numbered editions appear below the current catalog. Numbered sessions store ordered question IDs. Their records resolve against the installed or archived edition in SQLite.

## Color-vision and psychological content

The reviewed official Armenian A/B/C PDFs did not contain a separately identifiable color-vision or psychological screening question section. Searches and visual review found no Ishihara plates, color-blindness or color-vision screening questions, or psychological screening items. This finding is limited to these ten theory-question PDFs. The documents do not establish the availability or content of screening elsewhere in the Armenian licensing or medical process. [Road Police examination index](https://roadpolice.am/hy/viv-exam)

The audit reused the verified local files. It checked all 350 PDF pages for relevant headings and Armenian and English screening terms, and visually reviewed contact sheets of the 706 distinct diagrams. It also examined near matches. Group 2, page 3, question 13 refers to a person's physical or mental condition in the context of a forced stop. Group 2, page 17, question 77 asks about medical documentation. Group 6, page 7, question 16 asks about traffic-light signals. These are theory questions about driving rules.

| Group | Official Armenian file | Pages |
| ---: | --- | ---: |
| 1 | [PDF](https://roadpolice.am/exam/abc/hy/1.pdf?v=1793943078) | 52 |
| 2 | [PDF](https://roadpolice.am/exam/abc/hy/2.pdf?v=1793943078) | 18 |
| 3 | [PDF](https://roadpolice.am/exam/abc/hy/3.pdf?v=1793943078) | 9 |
| 4 | [PDF](https://roadpolice.am/exam/abc/hy/4.pdf?v=1793943082) | 75 |
| 5 | [PDF](https://roadpolice.am/exam/abc/hy/5.pdf?v=1793943082) | 56 |
| 6 | [PDF](https://roadpolice.am/exam/abc/hy/6.pdf?v=1793943082) | 37 |
| 7 | [PDF](https://roadpolice.am/exam/abc/hy/7.pdf?v=1793943082) | 49 |
| 8 | [PDF](https://roadpolice.am/exam/abc/hy/8.pdf?v=1793943084) | 10 |
| 9 | [PDF](https://roadpolice.am/exam/abc/hy/9.pdf?v=1793943086) | 35 |
| 10 | [PDF](https://roadpolice.am/exam/abc/hy/10.pdf?v=1793943086) | 9 |

## Android builds

| Build | APK under `build/app/outputs/flutter-apk` | Signature | Official content |
| --- | --- | --- | --- |
| Internal review | `app-review-debug.apk` | Android Debug | 1,050 questions and 706 diagram files |
| Production release | `app-production-release.apk` | Android Debug fallback | Zero official review assets |

Both APKs use `am.goodstart.good_start`. The release variant uses the configured debug fallback on this machine. Public reuse clearance for the official bank and distribution signing remain outstanding. iOS compilation and hardware testing remain pending.

## Galaxy A54 verification

The Samsung Galaxy A54 connected through Wireless Debugging. An in-place install of the internal APK succeeded and cold-launched the existing app. The installed catalog exposed Test 1 with its 20-question count. SQLite checksums matched for the pre-existing active attempt, result history and settings after installation.

The isolated review QA package opened and verified all 53 sets with Dart HTTP requests blocked. It checked the first-attempt flow, closed and reopened SQLite, restored the original question and answers, and verified resume, cancellation and restart. It checked that restarting preserved the existing full-group attempt, prior scores and the bookmark. Completing Test 53 produced the expected 9/10 and 90% catalog score, and a new attempt could be opened. The original diagram rendered and supported pinch zoom and panning. Closing the viewer preserved the answer, and a separate device scenario verified the exam countdown with the viewer open. No crash or UI exception occurred in the numbered suite.

`flutter pub get` resolved the dependencies, `flutter analyze` found no issues, and all 10 local Flutter tests and the Python staging test passed. The numbered review device suite and the existing regression suite each passed both scenarios. Flutter attached to the installed Good Start debug process. The numbered resume test reopened the SQLite file on the A54, and the original app was cold-launched after the in-place update. Physical phone reboot was outside this run.
