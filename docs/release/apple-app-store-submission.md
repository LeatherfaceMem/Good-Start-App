# App Store submission

| Field | Value |
| --- | --- |
| App name | Good Start — Driving School |
| Subtitle | Offline driving theory |
| Version and build | 1.2.2 (5) |
| Bundle ID | `am.goodstart.goodStart` |
| Category | Education |
| Keywords | driving,driving theory,road signs,driving test,practice,Armenia,offline |
| Copyright | 2026 followed by the confirmed legal rights-holder name. Confirm the seller identity in App Store Connect. |
| Supported devices | iPhone and iPad, iOS/iPadOS 15 or later |
| Contact | goodstartcontact@gmail.com |
| Privacy | [Privacy Policy](https://leatherfacemem.github.io/good-start-legal/privacy/) · [Proposed App Privacy answers](apple-app-privacy.md) |
| Support | [Support website](https://leatherfacemem.github.io/good-start-legal/support/) |
| Distribution IPA | Pending Apple signing setup. See the [release report](FINAL_RELEASE_REPORT.md). |

## Description

Study for the Armenian driving theory exam in Armenian, Russian or English with 53 numbered practice tests. Review original diagrams, bookmark questions and continue unfinished attempts. The custom Good Start mock exam has 23 questions and a 30-minute timer. Use the essential study functions offline without an account. Good Start is an independent education app. Public knowledge questions are attributed to Armenia’s Road Police. The color-image exercises are for study practice.

Use English (U.K.) as the primary listing locale for Armenia. App Store Connect provides English and Russian metadata localization. Armenian remains a selectable language inside Good Start. [App Store supported metadata locales](https://developer.apple.com/help/app-store-connect/reference/app-information/app-store-localizations)

**Русская локализация** Good Start — Автошкола. Подзаголовок «Теория вождения офлайн». Готовьтесь к теоретическому экзамену по вождению в Армении с помощью 53 тестов на армянском, русском или английском. Изучайте дорожные схемы, сохраняйте вопросы и продолжайте незавершённые попытки. В пробном экзамене 23 вопроса, время ограничено 30 минутами. Основные функции доступны без интернета и учётной записи. Good Start — независимое образовательное приложение.

## App Review notes

Launch the app, dismiss or complete onboarding, then open Tests for numbered practice, Topics for First Aid and color-image exercises, or Mock exam. Change the language in More → Settings. No review account is needed. Question files and media ship with the app. Answers, bookmarks, settings and exam history stay in the app’s local SQLite storage. The Reset learning progress confirmation in Settings clears practice records and bookmarks. Color-image exercises are educational and do not provide a medical diagnosis. Good Start does not represent or claim endorsement by an Armenian government agency.

Complete the current age-rating questionnaire using the actual text and images. Review first-aid text when answering health or injury categories. The source review did not identify custom cryptography. Confirm the final archive's encryption declarations and export-compliance applicability, including bundled SDKs, before setting the App Store Connect answer. Xcode 26.5 is configured, above the current minimum of Xcode 26 with the iOS 26 SDK. [Apple requirements](https://developer.apple.com/news/upcoming-requirements/) · [Export compliance](https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance/)

Provide at least one genuine iPhone Dynamic Island medium-display screenshot and one iPad 13-inch screenshot, because the app supports iPad. Use 1–10 screenshots per device size, JPEG or PNG without alpha. For iPhone 17 choose an accepted medium-display resolution such as 1,206 × 2,622. For a supported 13-inch iPad use an accepted portrait size such as 2,064 × 2,752. Capture Armenian and Russian app views. Verify the asset sizes for the enabled App Store Connect listing localizations. [Apple screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications)

The local `release/GoodStart-iOS-Store-Screenshots.zip` contains checked Armenian, Russian and English captures for both sizes. Select English screenshots for the primary English (U.K.) listing and Russian screenshots for the Russian listing. [Release report](FINAL_RELEASE_REPORT.md)

## Secure signing setup

1. In the Apple Developer account, confirm active membership and the correct Team, then register the explicit ID `am.goodstart.goodStart` if the team has not registered it.
2. In App Store Connect, use **Users and Access → Integrations → App Store Connect API** to create or select an authorized team API key with the role needed to manage distribution signing. Keep the .p8 file in private storage.
3. In Codemagic, open the Good Start application's account settings, select **Integrations → App Store Connect**, and add the Issuer ID, Key ID and private .p8 via the secure form. Do this inside Codemagic.
4. Under **Code signing identities**, fetch or upload an Apple Distribution certificate with its private key and add an App Store provisioning profile for the exact bundle ID and Team. Only use signing material authorized by that Team.
5. Run `good-start-ios-app-store-release` on `main` at the intended source commit. Download the IPA and checksum from the completed run. The validation step checks the arm64 iPhoneOS archive, Apple Distribution signature, unexpired App Store profile, Team, entitlements, build version, privacy manifests, and packaged offline assets. The owner controls any TestFlight or App Store upload. [Codemagic signed build guide](https://docs.codemagic.io/yaml-quick-start/first-signed-build/) · [Apple provisioning profile validation](https://developer.apple.com/documentation/technotes/tn3125-inside-code-signing-provisioning-profiles)
