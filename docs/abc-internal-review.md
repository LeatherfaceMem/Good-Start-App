# Good Start Armenian A/B/C internal review

The ten Armenian A/B/C links on the live Road Police index matched the validated local PDF snapshot. The preparation script checked the cached PDFs against their recorded SHA-256 values and reused the original SQLite extraction. [Road Police examination index](https://roadpolice.am/hy/viv-exam)

| Group | Official PDF | PDF questions | Imported | Verified keys | Verified diagrams |
| ---: | --- | ---: | ---: | ---: | ---: |
| 1 | [PDF](https://roadpolice.am/exam/abc/hy/1.pdf?v=1793943078) | 147 | 147 | 147 | 126 |
| 2 | [PDF](https://roadpolice.am/exam/abc/hy/2.pdf?v=1793943078) | 82 | 82 | 82 | 10 |
| 3 | [PDF](https://roadpolice.am/exam/abc/hy/3.pdf?v=1793943078) | 59 | 59 | 59 | 0 |
| 4 | [PDF](https://roadpolice.am/exam/abc/hy/4.pdf?v=1793943082) | 181 | 181 | 181 | 180 |
| 5 | [PDF](https://roadpolice.am/exam/abc/hy/5.pdf?v=1793943082) | 136 | 136 | 136 | 133 |
| 6 | [PDF](https://roadpolice.am/exam/abc/hy/6.pdf?v=1793943082) | 95 | 95 | 95 | 88 |
| 7 | [PDF](https://roadpolice.am/exam/abc/hy/7.pdf?v=1793943082) | 127 | 127 | 127 | 114 |
| 8 | [PDF](https://roadpolice.am/exam/abc/hy/8.pdf?v=1793943084) | 53 | 53 | 53 | 4 |
| 9 | [PDF](https://roadpolice.am/exam/abc/hy/9.pdf?v=1793943086) | 119 | 119 | 119 | 60 |
| 10 | [PDF](https://roadpolice.am/exam/abc/hy/10.pdf?v=1793943086) | 51 | 51 | 51 | 0 |
| **Total** | **10 PDFs** | **1,050** | **1,050** | **1,050** | **715** |

All ten groups passed the same checks. The validator matched each cover count, source number, prompt, ordered option text and printed answer marker. It normalized layout whitespace during text comparison. It found each diagram in the region between its question heading and the next heading, then matched the stored crop to the pixels rendered from that region. The 715 illustrated questions reference 706 distinct PNG files. The APK check resolved all 706 asset references. The validator found zero missing crops, duplicate IDs or unresolved extraction or association errors in this internal edition.

## Build

- APK `build/app/outputs/flutter-apk/app-review-debug.apk`
- Android application ID `am.goodstart.good_start`
- Version `1.1.0+2`, signed with the Android Debug certificate
- Offline bank version `abc-hy-2026-11-20-internal-1`
- Both production APKs, debug and release, contain zero official review assets. The generated bank and diagrams are Git-ignored.

## Samsung Galaxy A54

The Android 16 Galaxy A54 connected at `192.168.0.130:42367` using Wireless Debugging. The signed review APK installed in place using `adb install -r`, and the app cold-launched successfully. A readback from the installed app's SQLite database confirmed 1,050 questions. Checksums for the existing settings, attempt history and active-session records matched before and after the installation.

The isolated review QA package opened all ten groups on this phone with Dart HTTP requests blocked. It confirmed per-group counts and PDF order, opened an official diagram full screen, verified pinch zoom and panning, and preserved the selected answer when closing the viewer. It completed all 51 questions in Group 10 and verified 50 correct answers, one incorrect answer, and the saved result and bookmark after reopening SQLite. A separate timed scenario verified that the countdown continued with the image viewer open. No crash or Flutter exception occurred in the passing scenarios.

The question screen was visually checked on the A54 with and without an official diagram. The first cold activity launch after installation took 4.9 seconds as measured by Android. A debug QA memory sample during navigation measured approximately 320 MiB proportional set size. These figures are from the internal debug build.

## Automated checks

| Check | Result |
| --- | --- |
| Flutter dependencies | Resolved |
| `flutter analyze` | No issues |
| `flutter test` | 8 passed |
| Python staging parser test | 1 passed |
| Official PDF and import validation | 10 of 10 groups passed |
| Galaxy A54 existing QA suite | 2 passed |
| Galaxy A54 A/B/C review QA suite | 2 passed |
| Review APK signing and asset validation | Passed |
| Production release APK build and content exclusion | Passed |

## Release requirements

Public reuse clearance for the question compilation and original diagrams remains outstanding. Official mock-exam eligibility requires statutory section assignments and a verified source for the psychological screening questions. The internal bank is available in full-group practice. This milestone used Android hardware. iOS compilation and device QA remain pending. [Armenian copyright law, Article 4](https://www.arlis.am/hy/acts/86179) · [Decision 385-N](https://www.arlis.am/hy/acts/227433)
