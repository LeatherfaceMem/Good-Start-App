# Good Start privacy and data audit

Reviewed 24 November 2026. Scope covers the Flutter source, bundled assets, locked dependencies, Android release and Review QA merged manifests, and checked-in iOS configuration.

| Data | Source and storage | Purpose | Transmission and sharing | Retention and deletion |
| --- | --- | --- | --- | --- |
| Attempts, answers, scores, timestamps, bookmarks | User activity in the device-private SQLite `state` table | Resume, score, review, and track practice | No app upload or developer sharing path identified | Settings → Reset learning progress deletes active sessions, numbered drafts and results, history, and bookmarks. It retains settings. |
| Language, theme, licence category, sound and haptic choices, onboarding | User-selected preferences in the same SQLite table | Configure the experience | No app upload path identified | Kept until changed or app data is removed. |
| Reminder schedule and time zone | User-selected settings, device time-zone identifier, and local notification scheduler | Schedule reminders at the selected time | Used locally by the app and operating system | Disabling reminders cancels the schedule. Android restores scheduled reminders after reboot. |
| Questions, correct answers and images | Bundled read-only SQLite and image assets. The app also caches content editions in a separate `bank` table in its local database. | Offline study and compatibility with historical sessions | Bundled with the app | App updates can add editions while retaining saved attempts. The bundled SQLite contains question content and provenance. |
| External visits and support posts | External browser. GitHub Pages hosts the site and GitHub Issues hosts public support posts. | Source attribution, privacy policy and support | The app passes the destination URL to the browser. The source, GitHub and the browser process visits according to their own policies. Public issues may include details the writer chooses to post. | No in-app support form or attachment upload. GitHub account and issue controls apply to public posts. |

Evidence comes from `lib/study.dart` (SQLite, reset, bundled data), `lib/reminders.dart` (local time zone, permissions, scheduling), `lib/answer_sounds.dart` (bundled audio), `lib/navigation.dart` (external URL launch), `assets/school.json`, and both platform configurations.

- Source and lockfile review found no authentication, API client configured by the app, ad network, analytics, crash-reporting SDK, tracking identifiers, camera, microphone, or location access. Transitive HTTP libraries are present. App code uses bundled sound assets and sends link navigation to the system browser.
- The merged Android production release manifest includes notifications, reboot handling, vibration, and an app-local receiver permission. The debug manifest adds Internet permission for development. The production manifest sets `allowBackup="false"`. Platform behavior for device transfers can vary.
- The iOS app declares its local link scheme and localized app metadata. The checked-in app plist has no camera, microphone, location, or tracking purpose strings. iOS notification authorization is requested when the user enables reminders. A fresh iOS archive is needed to verify embedded privacy manifests, required-reason API declarations, and final linked SDKs. iOS system backup can depend on device settings.
- Release-build network traffic and OS-level backup behavior have not been independently measured. The proposed store answers are based on available source and build evidence.

The public policy describes the app and lists the owner-provided support email `goodstartcontact@gmail.com`. The policy also identifies the project's public account. The store seller name remains to be confirmed. [Privacy policy](https://leatherfacemem.github.io/good-start-legal/privacy/) · [Support](https://leatherfacemem.github.io/good-start-legal/support/)
