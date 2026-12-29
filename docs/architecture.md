# System Architecture

Privacy Guard separates **on-device Android privacy auditing** from **cloud-hosted exploratory ML & SHAP inference** while isolating user identity and compliance state in Firebase.

## High-Level Architecture

```mermaid
flowchart TB
    subgraph Mobile["Flutter Android App (com.privacyguard.app)"]
        Splash["Branded Splash (_StartupLoadingScreen)"]
        Auth["AuthGate (Firebase Auth + Email Verification)"]
        Bio["BiometricLockScreen (local_auth)"]
        Terms["TermsGate (TermsAcceptanceScreen)"]
        Dash["DashboardScreen (5 Tabs)"]
        Scan["SecurityScanScreen (Cyber Device Lab)"]
        Pred["BehaviorPredictorScreen (ML + SHAP)"]
    end

    subgraph Android["Native Android (Kotlin)"]
        MA["MainActivity (FlutterFragmentActivity)"]
        PA["PrivacyAuditHelper (PackageManager)"]
        DS["DocumentScanHelper (PDFBox + ML Kit OCR)"]
        NH["NotificationHelper + WorkManager + ForegroundService"]
    end

    subgraph Cloud["Cloud Services"]
        FB["Firebase Auth + Cloud Firestore"]
        Render["Render Flask API (Gunicorn)"]
        Models["7 Joblib Pipelines + SHAP Explainers"]
    end

    Splash --> Auth --> Bio --> Terms --> Dash
    Auth <--> FB
    Terms <--> FB
    Dash --> Scan
    Dash --> Pred
    Scan <-- "MethodChannel: privacy_audit & notifications" --> MA
    MA --> PA
    MA --> DS
    MA --> NH
    Pred <-- "HTTPS JSON (/health, /metrics, /predict)" --> Render
    Render --> Models
```

## Authentication & Compliance Sequence

```mermaid
sequenceDiagram
    participant U as User
    participant AG as AuthGate
    participant FA as Firebase Auth
    participant BL as BiometricLockScreen
    participant TG as TermsGate
    participant FS as Cloud Firestore
    participant DB as DashboardScreen

    U->>AG: Launch App
    AG->>FA: Listen authStateChanges
    alt Not signed in
        AG-->>U: WelcomeScreen / SignInScreen
    else Email not verified
        AG-->>U: VerifyEmailScreen
    else Verified session
        opt Biometric Lock enabled & not unlocked this launch
            AG->>BL: Prompt Android BiometricPrompt
            BL-->>AG: Unlocked
        end
        AG->>TG: Check /users/{uid}/preferences/terms_acceptance
        TG->>FS: Read termsAccepted & termsVersion
        alt Version not accepted
            TG-->>U: TermsAcceptanceScreen
            U->>FS: Save termsAccepted=true, termsVersion, serverTimestamp
        end
        TG-->>DB: Enter Authenticated Dashboard
    end
```

## Key Communication Channels
1. **Firebase (`AuthService`, `TermsService`):** Manages user identity, email verification, and UID-scoped Firestore documents (`/users/{uid}` and `/users/{uid}/preferences/terms_acceptance`).
2. **Platform Channels (`MainActivity.kt`):**
   - `com.privacyguard.app/privacy_audit`: App discovery, single-app permission inspection, file/folder pickers, and document scanning.
   - `com.privacyguard.app/notifications`: Android 13+ `POST_NOTIFICATIONS` status/request, App Notification Settings intent, foreground scan notification, and WorkManager scheduling.
3. **Flask REST API (`MlPredictionService`):** Communicates over HTTPS with `GET /health`, `GET /metrics`, and `POST /predict`, including cold-start retry handling (`502`/`503`/`504` and timeouts).
