# Apple App Privacy draft

Reviewed 24 November 2026. Proposed App Store Connect answer is **Data Not Collected** once confirmed against the iOS archive and linked SDKs. The implementation stores practice records, preferences, and bookmarks on-device. Reminder scheduling uses the local time-zone identifier and system notifications. No app telemetry, tracking, identifiers sent to a developer service, or app account flow was identified.

| App Store Connect topic | Proposed answer |
| --- | --- |
| Contact information, identifiers, usage, diagnostics, location, and other categories | No in-scope app collection was found in the source and dependency review. A public GitHub issue can contain information the user chooses to submit through an external browser. |
| Data linked to the user and data used to track | None identified. No tracking authorization prompt or advertising SDK was found. |
| App privacy manifest | Runner declares no tracking and no collected data, and declares file metadata access for files in its app container under `C617.1`. Reviewed the bundled package privacy declarations for SQLite, local notifications, time zone and URL launching. Inspect the distribution archive and linked SDKs before submission. |
| Privacy Policy URL | Verified public HTML and localized variants. |
| Support URL | Public HTML with the direct support email supplied by the project owner. GitHub Issues is also available for public reports and requires a GitHub account to submit. Confirm the App Store seller name and any additional contact fields required for the selected regions. |

The App Store Connect form has not been submitted. [Apple App Privacy details](https://developer.apple.com/app-store/app-privacy-details/) · [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) · [Support URL requirements](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information)
