# Setup & Deployment Guide

## 1. Prerequisites
- Flutter SDK (Dart `^3.14.4`)
- Android Studio / Android SDK (API 33+ target, Java 17)
- Python `3.11+` (for running or testing `ml_backend/` locally)
- Firebase project (`privacy-guard-project`) with Email/Password and Google Sign-In enabled

## 2. Flutter Application Setup
```powershell
git clone https://github.com/sazida6501/Privacy-Guard.git
cd Privacy-Guard
flutter pub get
```

### Running on Android
```powershell
flutter run
```
To override the production Render backend URL (`https://privacy-guard-dybk.onrender.com`) with a local emulator Flask server:
```powershell
flutter run --dart-define=ML_BACKEND_URL=http://10.0.2.2:5000
```

### Building a Release APK
```powershell
flutter build apk --release
```
Output: `build/app/outputs/flutter-apk/app-release.apk`.
*(Note: `android/app/build.gradle.kts` uses the debug signing config for release builds by default; configure an upload keystore and register release SHA-1/SHA-256 fingerprints in Firebase before Google Play publication.)*

## 3. Flask ML Backend Setup (`ml_backend/`)
```powershell
cd ml_backend
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
python app.py
```
- **Train / Regenerate Models:** `python train.py` (uses `scikit-learn==1.9.1`).
- **Run API Tests:** `pytest tests/test_api.py -v`.
- **Render Deployment (`ml_backend/render.yaml`):**
  - Root Directory: `ml_backend`
  - Build Command: `pip install --upgrade pip && pip install -r requirements.txt`
  - Start Command: `gunicorn --bind 0.0.0.0:$PORT --workers 2 --timeout 120 app:app`
  - Health Check Path: `/health`

## 4. Firestore Security Rules
Deploy `firestore.rules` with Firebase CLI:
```powershell
firebase deploy --only firestore:rules
```
