# Google Play Data Safety draft

Reviewed 24 November 2026. Use these answers for the audited implementation after confirming them against the signed Play artifact and any other active variants distributed under the same listing.

| Play Console topic | Proposed answer |
| --- | --- |
| Data collected by the app | No data collected, based on the absence of app-controlled off-device transmission. Practice records, preferences, and reminder scheduling are local. |
| Data shared by the app | No data shared. External URLs do not contain learning records or user identifiers. |
| Collection purposes and encryption in transit | No in-scope data transfers identified. Confirm the signed build before answering release-form follow-ups. External sites use their own services and policies. |
| Account creation and deletion | No accounts are created in the app. |
| User data deletion | Settings → Reset learning progress deletes attempts, answer history, and bookmarks. OS controls remove remaining local app settings and files. |
| Privacy policy | The public HTTPS HTML page identifies Good Start and describes data use, retention, deletion, and a general privacy contact. The app also displays a localized offline copy. |

The merged production release manifest was inspected. The Review QA debug manifest includes development Internet permission. Reassess the disclosure if a release adds app telemetry, cloud sync, an in-app support form, or new data-handling SDKs. The form has not been submitted. [Google Play User Data policy](https://support.google.com/googleplay/android-developer/answer/10144311) · [Good Start Privacy Policy](https://leatherfacemem.github.io/good-start-legal/privacy/)
