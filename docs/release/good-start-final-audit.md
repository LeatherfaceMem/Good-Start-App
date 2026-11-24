# Good Start release audit

Review date 24 November 2026. The release milestone remains open. The live legal pages, source review and Flutter localization infrastructure are available. The Russian and English release question banks still require verified answer identities and a redistribution decision.

## Question banks

| A/B/C group | Armenian bundled | Russian staged | English staged |
| --- | ---: | ---: | ---: |
| 1 | 147 | 147 | 147 |
| 2 | 82 | 82 | 82 |
| 3 | 59 | 59 | 59 |
| 4 | 181 | 181 | 181 |
| 5 | 136 | 136 | 136 |
| 6 | 95 | 95 | 95 |
| 7 | 127 | 127 | 127 |
| 8 | 53 | 53 | 53 |
| 9 | 119 | 119 | 119 |
| 10 | 51 | 51 | 51 |
| **Total** | **1,050** | **1,050** | **1,050** |

- The Armenian catalog has 53 numbered sets, with 20 questions in each of the first 52 and 10 in the last. Its 715 illustrated questions use 706 distinct traffic diagrams. The 77 Armenian psychological practice questions use 77 further images. The checked-in SQLite database and 783 images passed the complete catalog verifier, including the fingerprint of existing prompt, answer and diagram associations.
- Group 10 contains 49 first-aid questions in each source language. Questions 33 and 34 are injury-mechanism questions and remain in numbered practice. The Russian and English first-aid records are staged with the rest of Group 10. The app currently bundles the 49 Armenian first-aid records.
- All 20 Russian and English PDFs were downloaded from the A/B/C section of the Road Police index. The audit compared the extracted prompts, ordered options and 2,100 printed keys against a second PDF parser. Group and question identifiers, option counts and correct positions agree with the Armenian edition. No missing source positions, text-order flags or key-page mismatches remained. Distractor equivalence across languages still needs review before old responses can be remapped reliably.
- The source-PDF check found matching embedded raster digests and overlapping text at all 715 diagram positions in each new language. A vector check found only white rectangular backgrounds intersecting the embedded diagrams. Rendered crops differed at 108 Russian and 226 English positions. The manifest records those positions and the independent source comparison.
- Provider pages identify the existing psychological material as practice examples. There were no verified English or Russian versions for the 77 bundled items in the sources reviewed. Drafts cover all 77 in each language with unchanged options ordering, keys and image references. These drafts remain outside the app and require editorial review. The original 77 Armenian items remain bundled.

The source manifest records each exact download URL, local filename, SHA-256, counts, and unresolved verification status. The PDFs, staged source records, and the question-only `questions-review.sqlite` with 2,100 candidates keyed by canonical ID are in the ignored local directory `build/question-review/abc-translations/`. The psychological draft can be regenerated with `python tool/draft_psychological_translations.py build/question-review/psychological-translation-drafts.json`. [Question source manifest](abc-translation-source-manifest.json) · [Road Police A/B/C index](https://roadpolice.am/hy/viv-exam) · [bibip practice source](https://bibip.am/hy/practice/11)

## Localization, saved progress and offline behavior

Good Start exposes Armenian, Russian, and English interface settings. The current app keeps the Armenian question bank bundled, and question screens label the Armenian fallback in Russian and English. The UI switches verified offline display records when they are present. The test title and answer review follow the active interface language.

The optional `question_translation` table in the bundled database uses the primary key `(canonical_identity, language)` and a JSON `record`. The record carries the original prompt and options for revision matching, the translated question in source display order, and an explicit position-to-canonical-answer mapping. The catalog verifier rejects unknown identities, malformed mappings, inconsistent correct keys, invalid official source provenance, and invalid diagram paths or checksums. Existing user SQLite tables, bookmarks, practice IDs, historical answers, and timer deadlines use the canonical data. A widget test changed language during an existing session with a deliberately reordered translation, verified the original stored answer and bookmark, and checked the missing-language notice.

The full Russian and English source text remains in the local review directory, so the release app cannot yet be tested with those two complete question banks.

## Privacy and Support

The reviewed site is published on GitHub Pages over HTTPS. All language routes loaded publicly and rendered correctly at 360 and 1,280 CSS pixels. The localized pages expose the owner-supplied address `goodstartcontact@gmail.com`. GitHub Issues remains available for public bug reports. Settings opens the localized Support URL and an offline-readable copy of the policy with a localized online link.

| Language | Privacy Policy | Support |
| --- | --- | --- |
| Armenian | [Privacy](https://leatherfacemem.github.io/good-start-legal/privacy/) | [Support](https://leatherfacemem.github.io/good-start-legal/support/) |
| Russian | [Privacy](https://leatherfacemem.github.io/good-start-legal/ru/privacy/) | [Support](https://leatherfacemem.github.io/good-start-legal/ru/support/) |
| English | [Privacy](https://leatherfacemem.github.io/good-start-legal/en/privacy/) | [Support](https://leatherfacemem.github.io/good-start-legal/en/support/) |

Store privacy answers are drafts based on source, dependencies and available manifest evidence. The store forms remain unsubmitted. The actual store seller name remains unconfirmed. [Privacy data audit](privacy-data-audit.md) · [Google Play Data Safety draft](google-play-data-safety.md) · [Apple App Privacy draft](apple-app-privacy.md)

## Android

The Samsung Galaxy A54 connected by Wireless Debugging and ran the `reviewqa` flavor with isolated SQLite test databases. The user's production installation and data were left in place. The tests exercised onboarding, practice scoring, image zoom, SQLite initialization and reload, progress and bookmarks, history, appearance settings, and answer sounds. They used blocked app HTTP to check offline paths while keeping the wireless debug connection available.

In the initial run, seven cases passed and one failed because the old test expected the legacy primer diagram on the current numbered catalog. The corrected test selects the image and key from the current Test 1 record. All eight integration cases then passed on the Galaxy A54 against app commit `b9b79ce`. `flutter pub get`, `flutter analyze --no-pub`, and all 17 Flutter unit and widget tests passed.

The 30-minute Good Start custom mock draws three unique psychological items, 19 unique theory items, and one final first-aid item. Device tests exercised the 3/3 screening gate, interruption and SQLite restore, answer checking, and the timer while a diagram was open. The scoring threshold is 18 out of 20 knowledge questions. This configuration is the Good Start custom mock.

The normal Flutter entry point also launched on the A54. The English settings screen opened the offline Privacy Policy dialog with the confirmed email. Both the online policy action and the Support action handed off to Samsung Internet. The localized URLs and deployed page content were separately verified over HTTPS.

## iOS

Codemagic built commit `b9b79ce` with Flutter 3.47.7 and Xcode 26.5. The workflow verified the ARM64 simulator binary and bundled catalog, packaged `Runner.app`, and ran five passing tests on an iPhone 17 simulator with iOS 26.5. These covered offline SQLite and persistence, psychological and first-aid practice, the custom mock exam, numbered practice and resume, and the diagram viewer timer. The iOS run used the catalog currently bundled in the app. Appetize opened a sign-in screen, so Appetize testing remains pending. [Codemagic simulator build](https://codemagic.io/app/6b046ed9eb4e0d211885795c/build/6b057dd3d17d55100e0fbad1)

## GitHub

| Repository | Branch | Verified push |
| --- | --- | --- |
| [Good-Start-App](https://github.com/LeatherfaceMem/Good-Start-App) | `main` | `b9b79ce`, application and audit tooling |
| [good-start-legal](https://github.com/LeatherfaceMem/good-start-legal) | `main` | `ab3709a`, confirmed support email and email data-handling disclosure |

The app repository remains private. The public website repository contains the website files, font, license and Good Start logo. The only tracked SQLite file in the app is the bundled question catalog. The update keeps source PDF downloads, draft reviews, device databases and credentials out of both pushes.

## Remaining release work

- Review the distractors across all three language sources and fill the verified answer-identity mapping. The question IDs, option counts, printed keys and diagrams have been reconciled.
- Confirm the basis for public redistribution of the official question compilation and diagrams, and separately for the third-party psychological plates. Armenia requires the Ministry to publish the knowledge bank and excludes official documents from copyright in specified circumstances. The publications reviewed do not resolve the scope of reuse for each component. [Decision 385-N](https://www.arlis.am/hy/acts/227433) · [Armenian copyright law](https://www.arlis.am/hy/acts/86179)
- Review the psychological translation drafts and retain their third-party practice attribution.
- Bundle verified records and rerun the real multilingual, offline, persistence, and overflow checks on both platforms. Confirm the store seller identity and inspect the signed Android artifact and the iOS privacy manifests before making final submissions.
