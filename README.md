# Privacy Guard (Privacy AI)

Privacy Guard is a Flutter Android cybersecurity and empirical privacy-behavior research application that pairs **on-device Android privacy & document auditing** with an **exploratory Machine Learning and Explainable AI (SHAP)** prediction backend.

---

## 1. Project Overview
Mobile users frequently grant sensitive permissions without understanding the combined privacy risk, while privacy-behavior research seeks to model what drives protective user decisions. **Privacy Guard** addresses both in one modular Android application:
1. **Cyber Device Lab (On-Device):** Audits accessible installed applications via Android `PackageManager`, distinguishes *requested* vs. *granted* runtime permissions, evaluates transparent rule-based risk combinations (`High`, `Medium`, `Low`), and scans user-accessible local documents (PDF, image-based PDF via OCR, DOCX, and text).
2. **Research Behavior Predictor (ML + SHAP):** Connects to a Flask REST API serving 7 trained classification pipelines and SHAP feature-contribution explanations on `AnonymityPoll.csv` (`n = 784`, target `Tried.Masking.Identity`).

---

## 2. Problem Statement
- Many Android users cannot easily see which installed apps have been *granted* sensitive permissions (Camera, Microphone, Location, Contacts, Storage) versus merely *declaring* them, or understand why specific permission combinations elevate privacy risk.
- Existing consumer utilities often display opaque scores or simulated scans without explaining the underlying rules, and lack integration with transparent, explainable ML research tools.

---

## 3. Project Objectives
- Inspect accessible Android applications and permissions using supported `PackageManager` APIs without fabricating scan results or labeling legitimate apps as malware.
- Provide transparent, rule-based risk classifications (`High`, `Medium`, `Low`) and direct links to Android App Settings.
- Enforce real user authentication, email verification, versioned Terms & Conditions acceptance in Cloud Firestore, optional biometric app lock, and Android 13+ `POST_NOTIFICATIONS` runtime permission handling.
- Serve an exploratory 7-model ML comparison and per-prediction SHAP explanations from a reproducible Python/Flask backend.

---

## 4. Key Features
- **Branded Launch & Liquid Glass UI:** Theme-aware animated splash screen, translucent `BackdropFilter` glass cards (`GlassCard`), and Dark/Light/System theme persistence (`ThemeController`).
- **Firebase Authentication & Compliance Gates:** Email/Password sign-up & sign-in, Google Sign-In, email verification enforcement (`VerifyEmailScreen`), password reset, optional local Biometric App Lock (`BiometricAuthService` via `local_auth` + `flutter_secure_storage`), and versioned Terms & Conditions (`TermsService` in Cloud Firestore).
- **Dashboard:** Privacy Score overview card, 2×2 quick-action grid (Security Scan, App Analysis, Permission Manager, Cyber Device Lab), Research Behavior Predictor entry, and 5-tab navigation (`Dashboard`, `Permissions`, `Scan`, `Tips`, `Settings`).
- **Cyber Device Lab (`SecurityScanScreen`):**
  - Sequential one-app-at-a-time scanning with live progress and an active-scan Dynamic Island indicator (`DynamicIslandOverlay`, visible only while a scan is actively running).
  - Clickable High, Medium, and Low risk summaries and detailed per-app permission reports (`Granted`, `Denied`, `Not requested`, `Not available`).
  - Local document discovery and scanning (PDFBox text extraction, ML Kit OCR for image-based PDFs, DOCX, and text).
  - Real-time scan alerts and periodic WorkManager checks gated by Android `POST_NOTIFICATIONS` permission.
- **Research Behavior Predictor (`BehaviorPredictorScreen`):**
  - Connects to the Flask ML backend (`https://privacy-guard-dybk.onrender.com` by default, configurable via `ML_BACKEND_URL` or in-app URL field) with cold-start retry and `"Waking up ML service"` state.
  - Compares 7 ML models (`Logistic Regression`, `Decision Tree`, `Random Forest`, `K-Nearest Neighbors`, `Support Vector Machine`, `XGBoost`, `LightGBM`) using Accuracy, Balanced Accuracy, Precision, Recall, F1-score, ROC-AUC, ROC curves, and confusion matrices.
  - Displays global and local SHAP explanations (`LinearExplainer`, `TreeExplainer`, `KernelExplainer`).

---

## 5. Technology Stack
| Layer | Technologies |
| --- | --- |
| **Mobile Frontend** | Flutter, Dart (`^3.14.4`), `material_ui`, `http`, `shared_preferences`, `local_auth`, `flutter_secure_storage` |
| **Native Android** | Kotlin, Android `PackageManager`, Scoped Storage / `DocumentFile`, AndroidX WorkManager, `pdfbox-android`, Google ML Kit Text Recognition |
| **Auth & Database** | Firebase Core, Firebase Authentication, Google Sign-In, Cloud Firestore (`firestore.rules`) |
| **ML & XAI Backend** | Python `3.11`, Flask, Flask-CORS, Gunicorn, `scikit-learn==1.9.1`, XGBoost, LightGBM, SHAP, Pandas, NumPy, Joblib, Pytest |
| **Hosting** | Render Web Service (`ml_backend/render.yaml`) |

---

## 6. System Architecture
```
┌─────────────────────────────────────────────────────────────────────────┐
│                        Flutter Android App (Dart)                       │
│  Splash ─▶ AuthGate ─▶ BiometricLock ─▶ TermsGate ─▶ DashboardScreen    │
│     │                                                      │            │
│     ├── Firebase Auth / Google Sign-In / Cloud Firestore   │            │
│     ├── MethodChannel (privacy_audit & notifications) ─────┼──▶ Kotlin  │
│     └── HTTPS REST (MlPredictionService) ──────────────────┼──▶ Flask   │
└────────────────────────────────────────────────────────────┴────────────┘
```
See [docs/architecture.md](docs/architecture.md) for full Mermaid diagrams and module interactions.

---

## 7. Application Workflow
1. **Launch:** Native launch background transitions into the animated Privacy Guard splash screen (`800 ms` minimum) while `ThemeController` and Firebase initialize.
2. **Authentication:** Unauthenticated users see `WelcomeScreen` (Sign In / Create Account). Email/password accounts must verify their email before proceeding.
3. **Biometric & Terms Gates:** On subsequent launches, opted-in users authenticate via Android `BiometricPrompt`. First-time or updated-terms users accept versioned Terms & Conditions (saved to `/users/{uid}/preferences/terms_acceptance` in Firestore).
4. **Post-Login Permissions:** On entering `DashboardScreen`, the app offers optional biometric enrollment (after first email/password login) and checks/requests Android 13+ `POST_NOTIFICATIONS` once.
5. **Auditing & ML Research:** Users run local app/document audits in **Security Scan** or submit survey inputs to **Research Behavior Predictor** for live Flask + SHAP predictions.

---

## 8. Android Permission Auditing & Risk Assessment
- `PrivacyAuditHelper.kt` queries `PackageManager` for accessible applications under Android package visibility rules (without `QUERY_ALL_PACKAGES`) and checks each declared permission's grant state (`Granted`, `Denied`, `Not requested`, `Not available`).
- Risk classification (`High`, `Medium`, `Low`) evaluates **granted** sensitive permissions and combinations (e.g., Camera, Microphone, Location, Contacts, Storage) rather than treating denied permissions as active risk.
- See [docs/privacy-auditing.md](docs/privacy-auditing.md) for full details.

---

## 9. Firebase Authentication, Google Sign-In & Theme Support
- **Firebase Auth & Google Sign-In:** Managed in [lib/services/auth_service.dart](lib/services/auth_service.dart) with isolated Firestore user records at `/users/{uid}` and `/users/{uid}/preferences/terms_acceptance`, enforced by [firestore.rules](firestore.rules).
- **Dark & Light Themes:** Implemented in [lib/theme/app_theme.dart](lib/theme/app_theme.dart) and persisted via `SharedPreferences` in [lib/services/theme_controller.dart](lib/services/theme_controller.dart) (`Dark`, `Light`, `System`).

---

## 10. Installation & Configuration

### Prerequisites
- Flutter SDK (Dart `^3.14.4`) and Android SDK (API 33+ recommended)
- Python `3.11+` (for local ML backend execution)
- A Firebase project configured for Android (`com.privacyguard.app`)

### Configuration
1. Copy `.env.example` if overriding environment values locally (never commit `.env`).
2. Ensure `android/app/google-services.json` and `lib/firebase_options.dart` match your Firebase project (`privacy-guard-project`).
3. To run the Flask ML backend locally:
   ```powershell
   cd ml_backend
   python -m venv .venv
   .\.venv\Scripts\Activate.ps1
   pip install -r requirements.txt
   python app.py
   ```

### Run the Flutter App
```powershell
flutter pub get
flutter run
```
*(To point Flutter at a local Flask server on an Android emulator: `flutter run --dart-define=ML_BACKEND_URL=http://10.0.2.2:5000`)*

---

## 11. Testing Instructions
- **Flutter Static Analysis & Tests:**
  ```powershell
  flutter analyze
  flutter test
  ```
- **Flask ML Backend Tests:**
  ```powershell
  cd ml_backend
  pytest tests/test_api.py -v
  ```

---

## 12. Screenshots
UI screenshots are not yet committed in `docs/screenshots/`. See [docs/screenshots/README.md](docs/screenshots/README.md) for the list of screens to capture from a physical device or emulator.

---

## 13. Project Folder Structure
```text
Privacy-Guard/
├── android/                  # Native Android Kotlin & Gradle configuration
├── docs/                     # Architecture, features, setup, auditing & screenshots guide
├── firestore_tests/          # Firestore security rules test suite
├── integration_test/         # Flutter integration tests
├── lib/
│   ├── main.dart             # App entry, Splash, AuthGate, TermsGate, Dashboard
│   ├── screens/              # Auth screens, Dashboard tabs, BehaviorPredictorScreen
│   ├── services/             # Auth, Biometric, Terms, Notifications, Privacy/Doc Scan, ML
│   ├── theme/                # Dark & Light Liquid Glass themes
│   └── widgets/              # GlassCard, PrivacyStatusCard, DynamicIsland, SHAP charts
├── ml_backend/               # Flask API, preprocessing, 7-model training, SHAP, Render config
├── test/                     # Flutter unit & widget tests
├── .env.example              # Safe environment variable template
├── CONTRIBUTING.md           # Contribution guidelines
├── LICENSE                   # MIT License
├── firebase.json             # Firebase CLI configuration
├── firestore.rules           # User-isolated Firestore security rules
└── pubspec.yaml              # Flutter dependencies
```

---

## 14. Limitations & Future Enhancements
- **Limitations:**
  - The Behavior Predictor is an exploratory study on `AnonymityPoll.csv` (`n = 784`), separate from Cyber Device Lab.
  - Android package visibility restricts app discovery to packages permitted without `QUERY_ALL_PACKAGES`.
  - Render's free web service spins down after 15 minutes of idle time (~45–60s cold start).
  - `android/app/build.gradle.kts` currently uses the debug signing config for release builds; replace with a production keystore before Google Play distribution.
- **Future Enhancements:**
  - Production upload keystore + Play Console release SHA fingerprints.
  - Integration of the dedicated 987-respondent mobile-app PMT survey dataset into `ml_backend/data/`.

---

## 15. Author
- **Sazida** — GitHub: [@sazida6501](https://github.com/sazida6501)
