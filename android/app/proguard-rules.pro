# Keep Room / WorkManager database implementations and workers instantiated via reflection in release builds
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.impl.WorkDatabase_Impl { <init>(...); *; }
-keep class * extends androidx.work.ListenableWorker { public <init>(...); }
-keep class com.privacyguard.app.PrivacyBackgroundScanWorker { *; }

# Suppress optional JPEG2000 dependency warning from pdfbox-android
-dontwarn com.gemalto.jp2.JP2Decoder
