# Android Privacy Auditing & Risk Methodology

## 1. Package Discovery & Visibility
`PrivacyAuditHelper.kt` uses Android's `PackageManager` APIs to discover applications permitted by the system under Android 11+ package visibility restrictions. `QUERY_ALL_PACKAGES` is **not** requested in `AndroidManifest.xml`.

## 2. Requested vs. Granted Permissions
For each inspected application, `PrivacyAuditHelper.kt` inspects `PackageInfo.requestedPermissions` and `PackageInfo.requestedPermissionsFlags` (`REQUESTED_PERMISSION_GRANTED`) to classify every sensitive permission accurately:
- **Granted:** Declared by the app and currently granted by Android.
- **Denied:** Declared by the app but not granted.
- **Not requested:** Not declared in the app's manifest.
- **Not available:** Metadata unavailable from the OS.

Privacy Guard never claims an app is actively accessing Camera, Microphone, or Location solely because a permission is requested, and never labels legitimate apps as malware.

## 3. Transparent Risk Classification
Risk severity (`High`, `Medium`, `Low`) is derived from **granted** sensitive permissions and combinations:
- **Denied** permissions do not inflate granted-permission risk scores.
- Each finding includes a plain-language explanation of which granted permissions triggered the rule and a button to open the app's Android permission settings (`Settings.ACTION_APPLICATION_DETAILS_SETTINGS`).

## 4. Local Document Auditing
`DocumentScanHelper.kt` scans user-accessible shared-storage files locally using Android Scoped Storage / `DocumentFile`:
- **PDFs:** Extracts text via `pdfbox-android`; falls back to Google ML Kit Text Recognition (OCR) for image-based PDFs.
- **DOCX & Text:** Extracts text locally and checks for suspicious URLs and masked PII patterns.
- Encrypted, unsupported, or oversized (`> 25 MB`) files are reported honestly without crashing or uploading file contents.
