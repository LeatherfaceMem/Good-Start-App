# Good Start

Good Start is an offline-first Flutter app for an Armenian driving school. It defaults to Armenian and offers Russian and English. It uses a local SQLite database for its installed question bank, active attempt, exam history, bookmarks and settings.

Good Start preloads the supplied car composition on cold start. Its 139 frames at 50 fps play once over about 2.5 seconds. Animation completion starts the shield, GOOD, START, and Armenian subtitle reveals in sequence. The completed branding holds for 550 ms before the 350 ms transition into the app. The same car loops during actual loading. Reduced-motion mode skips the extended animation. The launcher icons come from the supplied 1024-pixel icon. The animation's terms and credit are bundled and appear under About → View licenses. [Loading 49 | Car Types by Jeffrey Christopher](https://lottiefiles.com/free-animation/loading-49-car-types-svfruKtsBv) · [Lottie Simple License](https://lottiefiles.com/page/license)

## Galaxy A54 over Wi-Fi

Use Flutter 3.47.7 and Android SDK Platform Tools. In PowerShell from this folder:

```powershell
$env:ANDROID_HOME = "$env:USERPROFILE\AppData\Local\Android\Sdk"
$adb = Join-Path $env:ANDROID_HOME 'platform-tools\adb.exe'
flutter doctor -v
& $adb devices -l
& $adb mdns services
# If this computer has not been paired, open "Pair device with pairing code"
# on the Galaxy and use the address shown in that dialog.
$pairingAddress = Read-Host 'Phone pairing IP:port'
& $adb pair $pairingAddress
# Use the IP:port shown on the main Wireless debugging page.
$device = Read-Host 'Phone wireless debugging IP:port'
& $adb connect $device
& $adb devices -l
flutter devices
flutter pub get
flutter build apk --debug --flavor production
& $adb -s $device install -r build/app/outputs/flutter-apk/app-production-debug.apk
if ($LASTEXITCODE -ne 0) { throw 'In-place install failed. The installed app was kept.' }
& $adb -s $device shell am start -n am.goodstart.good_start/.MainActivity
flutter attach --app-id am.goodstart.good_start -d $device
```

Look for `Successfully paired` and `connected to`. ADB should list the device as `device model:SM_A546E`, and Flutter should list `SM A546E (mobile)`. Enter the pairing code at the ADB prompt. Both endpoints can change. Press `r` for hot reload or `R` for hot restart in the Flutter terminal.

### Tests and Android APK

```powershell
flutter analyze
flutter test
flutter test --no-uninstall --flavor qa -d $device integration_test/galaxy_test.dart
flutter drive --profile --no-dds --keep-app-running --flavor qa -d $device --driver=test_driver/galaxy_driver.dart --target=integration_test/galaxy_test.dart
flutter build apk --release --flavor production
```

The test commands target `am.goodstart.good_start.qa`, which has its own Android app storage. Flutter's device test runners can uninstall their target package, so run them on QA. Production uses `am.goodstart.good_start` and updates in place with `adb install -r`.

The APK is written to `build/app/outputs/flutter-apk/app-production-release.apk`. Without `android/key.properties`, the release build uses the Android debug certificate for local installation. For distribution, supply the store's upload keystore and these fields in the ignored `android/key.properties`:

```properties
storeFile=C:/secure/location/good-start-upload.jks
storePassword=YOUR_STORE_PASSWORD
keyAlias=YOUR_UPLOAD_ALIAS
keyPassword=YOUR_KEY_PASSWORD
```

Use the same signing identity for subsequent updates. Build the Play upload artifact with `flutter build appbundle --release --flavor production`. Use a macOS host with Xcode for the iOS build. Assign the Apple signing team for `am.goodstart.goodStart` in `ios/Runner.xcworkspace` and build with `flutter build ipa`.

### Verification on 20 November 2026

- Flutter analysis and six host tests passed. They covered splash sequencing, loading completion, a 320-pixel-wide layout at 1.5× text scale, printed answer validation, diagram references and configured exam quotas.
- Both Galaxy A54 integration scenarios passed under the isolated QA package. They covered Armenian onboarding, practice, timed submission and expiry, offline diagram zoom, bookmarks, settings, and reopening a seeded SQLite database with older study history.
- The production release APK installed and launched on the Galaxy A54. Device captures show the moving car and layered logo on cold start. The app returned from the background in the same process.
- A 32-frame Galaxy profile sample of Home-to-catalog navigation measured 8.5 ms build and 12.9 ms raster at the 90th percentile. The sample covers that navigation interaction.

The startup follow-up passed eight host tests and both isolated Galaxy A54 QA scenarios. The profile run captured 47 splash frames with 2.5 ms build and 11.8 ms raster at the 90th percentile. It recorded one build budget miss and two raster budget misses. The release cold-launch recording shows the system shield, car, wordmark, Armenian subtitle, and home screen in order. The release build resumed in the same process after backgrounding.

## Question bank

The app ships 12 original Armenian Good Start exercises in three practice sets, with two original diagrams. Each answer and explanation points to the applicable clause of Government Decision 955-N. The catalog labels these as Good Start exercises. The starter questions are in Armenian when the interface is set to Russian or English. [Armenian road rules, Decision 955-N](https://www.arlis.am/hy/acts/212587)

### Official bank review, 20 November 2026

The [20-group review report](docs/official-bank-review.md) includes the direct download and SQLite staging workflow, cover counts, extracted keys and diagram counts for every group, and the publication prerequisites. The catalog uses official group numbers and question order from approved PDF records. Existing Good Start exercise sets use their own labels.

The current Road Police index links 100 PDFs. Each licence group has ten documents in Armenian, Russian, English, Arabic and Persian. All 20 Armenian PDFs were staged locally along with an additional English D/T sample.

| Status | A/B/C Armenian | D/T Armenian |
| --- | ---: | ---: |
| Extracted into the review workspace | 1,050 | 1,380 |
| Printed answer markers captured | 1,050 | 1,380 |
| Diagram crops associated with a question | 715 | 796 |
| Official questions approved for production | 0 | 0 |
| Official questions excluded from production | 1,050 | 1,380 |

All extracted Armenian knowledge questions had printed answer markers. The automated page and question counts reconciled with the PDF covers. Editorial approval, diagram and answer checks, statutory section tags, and permission to redistribute the bank text and diagrams are still pending. Official psychological screening questions and answers remain a separate source requirement. Armenia’s copyright exception covers legal acts. Reuse rights for the question-bank compilation and diagrams remain unconfirmed. [Road Police index](https://roadpolice.am/hy/viv-exam) · [Armenian copyright law](https://www.arlis.am/hy/acts/86179)

The Autoschool V1/V2 catalogs use numbered practice sets and separate topic pages. Pro Drive’s October edition lists several different group counts, including 55 for A/B/C group 8 where the current Ministry PDF lists 53. TesakanTest identifies its English practice set as the previous edition. Varordakan’s November totals match the extracted totals. These sites were used for comparison. No redistribution grant was established for their content. [Autoschool V1](https://autoschool.site/Home/Tests?version=0) · [Autoschool V2](https://autoschool.site/Home/Tests?version=1) · [Autoschool topics](https://autoschool.site/Home/Topics?version=1) · [Pro Drive](https://prodrive.am/theory) · [A/B/C group 8 PDF](https://roadpolice.am/exam/abc/hy/8.pdf?v=1793943084) · [TesakanTest](https://www.tesakantest.am/?lang=en) · [Varordakan](https://varordakan.am/en/tests/)

Government Decision 385-N sets three screening questions, twenty knowledge questions distributed 2/15/2/1 across statutory sections, a 30-minute limit and an 18/20 pass threshold after screening. The rules remain in `assets/questions/exam_rules.json`. Official mock exam start requires enough verified questions in each section for the selected licence group and language. The automated device suite uses four clearly labeled fixtures and a short exam in an isolated QA database. [Decision 385-N, annex 1 §§14–20](https://www.arlis.am/hy/acts/227433)

### Internal Armenian A/B/C build

Use the validated local snapshot to prepare the internal practice bank. The verifier checks the ten Armenian links against the live index, then compares the SQLite records with the cached PDFs. It checks printed text, option order, answers, diagram placement and raster pixels. The report is written to `build/abc-review-validation.json`.

See the [A/B/C internal validation report](docs/abc-internal-review.md) for the group totals and build details.

```powershell
python -m pip install "PyMuPDF==1.26.7" "pdfplumber==0.11.9" "pypdfium2==5.13.0" "pypdf==6.21.4"
python tool/prepare_review_bank.py build/question-review/official-2026-11-20-validated --check-live
flutter build apk --debug --flavor review
flutter test --no-uninstall --flavor reviewqa -d <device-id> integration_test/review_bank_test.dart
```

The `review` debug flavor uses `am.goodstart.good_start` and the existing debug database. Install with `adb install -r` using the same signing identity. The `reviewqa` flavor uses `am.goodstart.good_start.reviewqa` for device tests. The generated bank is Git-ignored, and both flavors are debug-only. Production and the existing QA flavor build without these assets. The numbered practice catalog splits the verified bank into consecutive sets of up to 20 questions. Each test has its own unfinished attempt, and older full-group attempts remain available from Home. Official mock exam eligibility still requires the statutory section tags and verified screening questions. See the [numbered practice and screening audit report](docs/abc-numbered-practice.md).

### Stage and publish an approved revision

Use Python 3.10+ with `pdfplumber` for the current Road Police PDF layout. The script also accepts UTF-8 CSV and JSON exports and local HTML exports with a JSON script element whose ID is `good-start-question-bank`. CSV uses column names from the question schema, with `options` and `sets` as JSON arrays.

```powershell
python -m pip install pdfplumber
python tool/stage_bank.py abc-hy-8.pdf build/review-abc-hy-8 --source "https://roadpolice.am/exam/abc/hy/8.pdf?v=1793943084" --version 2026-11 --group ABC --language hy --number 8
python tool/stage_bank.py build/question-review/current-arm build/question-review/armenian-edition --source "https://roadpolice.am/hy/viv-exam" --version 2026-11
dart run tool/import_bank.dart --check path/to/approved-export.json
dart run tool/import_bank.dart path/to/approved-export.json
flutter build apk --release --flavor production
```

The staging commands produce `review.json` and diagram crops outside the app assets. PDF staging records question numbers, option order, printed answers, PDF pages and unassigned objects. Passing a parent directory combines its staged reviews into one export. Editors need to reconcile the report, check the diagram associations and key evidence, assign verified topics and exam sections, and provide a reuse reference. Exclude individual unresolved rows from an approved export and record those exclusions in the review notes. Place approved PNG, JPEG or WebP diagrams beside the export.

- The top level needs a unique `version`, an HTTPS `source`, a redistribution `permission` reference and a `questions` array.
- Each row needs an `id` stable within its language, `language` (`hy`, `ru` or `en`), `group` (`ABC` or `DT`), `section` (`psychological`, `law`, `traffic`, `vehicle` or `firstAid`), `topic`, `prompt`, two to five ordered `options`, a zero-based `key`, `verified: true`, `source` and `verificationReference`. PDF rows also require `sourceDocument`, `sourcePage`, `sourceGroup` and `number`. `sets` assigns numbered practice tests.
- Keep the staged `printedKey` when present. A changed key needs documented `answerReview` evidence. Add `explanationReference` for an explanation and the local filename in `image` for a diagram.

The publishing tool rejects duplicate question identities, repeated official positions, unresolved review flags, invalid keys and invalid diagram files. Official questions retain their positions even when similar questions recur in another group. The SQLite schema and database paths are compatible with version 1.0. New banks install by version, while saved attempts retain the original questions and keys. Older bank records remain available for historical bookmarks and results.

Good Start course, address and contact details require school-provided information.

Edit `assets/school.json` to supply them. `about`, `address`, course `title` and `description`, and social link `title` accept a string or an object keyed by `hy`, `ru` and `en`. Each social link also needs a `url`. Set `phone`, `email`, `mapUrl` and `privacyUrl` when those details are available.

The app accepts `goodstart://app/tests`, `goodstart://app/topics`, `goodstart://app/exam`, `goodstart://app/progress` and `goodstart://app/more`. Daily reminders are opt-in and use the device’s local time and notification authorization. Android schedules them inexactly.

## iOS validation

### Private iOS Simulator review

Codemagic's `good-start-ios-simulator` workflow builds the debug-only `review`
scheme on Apple silicon with Flutter 3.47.7 and Xcode 26.5. Flutter resolves
the current iOS plugins through the Runner's existing Swift Package Manager
integration. The build needs no Apple distribution signing.

The public checkout bundles the 12-question starter catalog. The private
review also bundles the validated Armenian A/B/C bank and its diagrams, plus
the 77 psychological practice exercises and original images. The 49 first-aid
questions come from the A/B/C bank. On first launch Flutter imports the
bundled JSON editions into SQLite. Progress stays in the separate SQLite
`state` table. The PDF source files and staging SQLite database stay local.

From a workspace with both validated review banks already staged, create the
archive using Python 3.11 or later:

```powershell
python tool/review_assets.py pack build/good-start-review-assets.zip
```

Use storage and simulator access approved for these materials. The project owner
reports authorization to use the selected third-party psychological materials in
the app. Public repository redistribution rights for those materials and for the
official question compilation and diagrams remain unconfirmed. Keep the archive,
signed download URL, Codemagic artifacts and Appetize session access private.

Upload the archive to approved private storage. In Codemagic, add the following
secure variables to the `good_start_review_assets` group and give this application
access to the group.

| Variable | Value |
| --- | --- |
| `GOOD_START_REVIEW_ASSETS_URL` | Private HTTPS download URL, such as a signed object URL valid throughout the build |
| `GOOD_START_REVIEW_ASSETS_SHA256` | SHA-256 printed by the packing command |

Start `good-start-ios-simulator` on `main`. The workflow checks the archive hash
and question and image inventory, runs a fresh offline SQLite test on an iPhone
17 simulator, then builds the normal app with
`flutter build ios --simulator --debug --flavor review --no-pub`.
Download `build/ios/iphonesimulator/GoodStart-iOS-Simulator.zip` from Codemagic
and use it for an authorized private Appetize test. The ZIP contains the ARM64
simulator `Runner.app` at its root.

### iPhone validation

The existing iOS Runner uses the same Dart code, brand assets, Armenian font, SQLite repository and exam rules as Android. The launch and Flutter host storyboards both use black. The Runner has an iOS 15.0 deployment target, the `am.goodstart.goodStart` bundle ID, the Good Start app icon and the `goodstart` URL scheme. The resolved SQLite, notification, time-zone and external URL plugins declare iOS support. Native notification delegation and Apple signing live in the iOS Runner.

From this same checkout on macOS with Xcode configured:

```bash
flutter doctor -v
flutter pub get
open -a Simulator
flutter devices
flutter run -d <ios_device_id>
flutter build ios --simulator
open ios/Runner.xcworkspace
flutter build ios
flutter build ipa
```

Set the Apple Development Team in the Runner target before signing for an iPhone. Configure the App Store Connect record and distribution signing before building the IPA. Check the cold launch, Reduce Motion, background and foreground behavior, iPhone and iPad safe areas, Armenian text scaling and diagram zoom, back gestures and deep links, SQLite persistence across an update, offline operation, and notification permission and delivery on an iPhone. The Windows audit could verify the configuration and shared code. An iOS build, simulator run, and iPhone run remain pending.
