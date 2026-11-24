# Google Play Data Safety

Reviewed 24 November 2026 against the signed 1.2.0 (3) Play bundle. Apply these answers to this build and reassess if another variant is distributed under the same listing.

| Play Console topic | Proposed answer |
| --- | --- |
| Data collected by the app | No data collected, based on the absence of app-controlled off-device transmission. Practice records, preferences, and reminder scheduling are local. |
| Data shared by the app | No data shared. External URLs do not contain learning records or user identifiers. |
| Collection purposes and encryption in transit | No in-scope app data transfers identified. External sites use their own services and policies. |
| Account creation and deletion | No accounts are created in the app. |
| User data deletion | Settings → Reset learning progress deletes attempts, answer history, and bookmarks. OS controls remove remaining local app settings and files. |
| Privacy policy | The public HTTPS HTML page identifies Good Start and describes data use, retention, deletion, and a general privacy contact. The app also displays a localized offline copy. |

The signed production manifest has notification, reboot, vibration and app-private receiver permissions. It does not request Android's Internet permission. Browser links are handed to the external browser. The form remains unsubmitted. [Google Play User Data policy](https://support.google.com/googleplay/android-developer/answer/10144311) · [Good Start Privacy Policy](https://leatherfacemem.github.io/good-start-legal/privacy/)
