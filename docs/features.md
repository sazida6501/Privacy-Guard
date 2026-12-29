# Features Overview

## 1. Authentication & Security Gates
- **Email/Password & Google Sign-In:** Implemented in `lib/services/auth_service.dart` with loading states, timeouts, and readable error mapping.
- **Email Verification:** Enforced by `AuthGate` before protected screens become accessible.
- **Biometric Login:** Optional post-login enrollment (`"Enable Biometric Login?"`) and launch unlock (`BiometricLockScreen`) using `local_auth` and `flutter_secure_storage` (stores only per-UID opt-in flags, never passwords).
- **Versioned Terms & Conditions:** First-time and version-updated acceptance saved to Cloud Firestore (`/users/{uid}/preferences/terms_acceptance`) via `TermsService`.

## 2. Liquid Glass UI & Themes
- Reusable `GlassBackground`, `GlassCard` (`BackdropFilter` + `ImageFilter.blur`), `PrivacyGuardLogo`, and `PressableScale` in `lib/widgets/glass_card.dart`.
- Full Dark, Light, and System theme switching persisted via `ThemeController`.

## 3. Cyber Device Lab (On-Device Auditing)
- **Sequential App Scanner:** Inspects accessible apps one at a time, updating the root `DynamicIslandOverlay` strictly during active scans and hiding it immediately on completion, error, or cancellation.
- **Risk Dashboard:** Clickable High, Medium, and Low risk summaries and per-app detail reports (`AppDetailReportScreen`) with direct **Open App Settings** support.
- **Local Document Scanner:** Scans accessible PDFs, image-based PDFs (ML Kit OCR), DOCX, and text files locally without uploading file contents.
- **Android Notifications:** Requests `POST_NOTIFICATIONS` once after first login on Android 13+, blocks notifications and background scheduling when denied, and offers Android Settings when permanently denied.

## 4. Research Behavior Predictor (ML + SHAP)
- Compares 7 trained models (`Logistic Regression`, `Decision Tree`, `Random Forest`, `K-Nearest Neighbors`, `Support Vector Machine`, `XGBoost`, `LightGBM`) against a Majority-Class Baseline.
- Displays Accuracy, Balanced Accuracy, Precision, Recall, F1-score, ROC-AUC, ROC curves, confusion matrices, global SHAP importance, beeswarm plots, and per-prediction SHAP waterfall contributions.
