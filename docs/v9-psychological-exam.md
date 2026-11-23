# Good Start V9 psychological practice and mock exam

## Internal content import

| Provider | Source items reviewed | Questions retained | Original images bundled |
| --- | ---: | ---: | ---: |
| bibip.am | 76 | 76 | 76 |
| varord.am | 9 | 1 | 1 |
| Total | 85 | 77 | 77 |

Varord items 1–7 and 9 matched bibip items 11–17 and 18 after visual comparison. Their source answer keys agreed. The app retains bibip’s original options and image for those eight rows and carries Varord’s source and image URLs as alternate provenance. Varord item 8 remains a separate exercise. [bibip Group 11](https://bibip.am/hy/practice/11) · [Varord psychological examples](https://varord.am/քննական-հարցեր/հոգեբանական-թեստեր)

bibip answers are mapped by the feed’s correct option ID. Varord answers follow the original option marked correct by its public quiz. Each retained record includes its stable ID, provider, original question and answer order, source page, image URL, key reference, and image SHA-256. The app labels these items as educational practice. Images are bundled byte for byte and use the existing full-screen pan and zoom.

The supplied authorization was used for this project’s internal review build. The generated bank and original images are excluded from Git and included only in the `review` and `reviewqa` flavors. The source inputs used for this import are in the ignored `build/v9-sources` directory. Rebuild the asset bank with `python tool/prepare_psychological_review.py build/v9-sources` after reviewing any source changes.

## Mock examination

New attempts contain 23 unique questions in a fixed structure: 3 psychological questions, 19 randomly selected questions from the verified Armenian A/B/C theory pool, and 1 first-aid question last. The 30-minute deadline is persisted. The theory pool excludes the first-aid and psychological pools, as well as Group 10 injury-pattern questions. Numbered practice retains all 1,050 source questions, and the First Aid topic still has 49 verified questions.

The app requires 3/3 screening to unlock the knowledge stage. The passing score for V9 is at least 18/20 on theory and first aid combined. The result shows screening, theory and first aid separately. The saved attempt contains the ordered IDs, question snapshot, answers, timer deadline, and format version. This also preserves previously saved V8 attempts and their original scoring. [Armenian examination rules, Annex 1 §§15–20](https://www.arlis.am/hy/acts/227433)

The Topics tab has Psychological Questions and First Aid Questions. The visible selector choices are A, AM, A1, B, B1, C, and C1. The app uses the shared Armenian A/B/C content for those choices.

## Build and deployment

- Internal APK: `build/app/outputs/flutter-apk/app-review-debug.apk`, using `am.goodstart.good_start` and the existing Android debug signature.
- ADB connected to the physical Samsung Galaxy A54 over Wireless Debugging. The in-place update launched successfully and registered all 77 items in SQLite. Checksums for the pre-existing saved state matched before and after installation.
- `flutter pub get` succeeded, `flutter analyze` found no issues, and all 14 local Flutter tests passed. All 77 image files in the APK matched their source SHA-256 values and decoded in the import audit.
- Device testing blocked Dart HTTP requests while opening psychological practice, verifying its image viewer and answer feedback, and opening all 49 First Aid questions. The numbered-test regression opened all 53 sets and covered saved drafts, results, bookmarks, image zoom, and the exam timer.
- The device ran the 23-question exam with the imported bank. It verified unique IDs, the 30-minute deadline, screening failure and success, a fresh draw, SQLite restore, and a scored first-aid answer at position 23. The focused rerun scrolled image-heavy answers fully into view before sending test taps.
- All seven device scenarios passed across the final runs. The legacy regression suite covered the splash and onboarding, navigation, bookmarks, offline starter diagrams, SQLite persistence, timer expiry, light and dark themes, and native practice-only sound playback with its persisted setting. No application crash was observed.
- The installed app was brought back to the foreground after testing. Flutter successfully attached to the running debug build after the in-place ADB install and launch. The phone’s original screen timeout was restored.
- The shared Flutter implementation uses platform-neutral assets and SQLite. iOS compilation and hardware verification remain pending.
