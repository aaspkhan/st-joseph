# Flutter Rules
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.**  { *; }
-keep class io.flutter.util.**  { *; }
-keep class io.flutter.view.**  { *; }
-keep class io.flutter.**  { *; }
-keep class io.flutter.plugins.**  { *; }
-keep class io.flutter.embedding.** { *; }

# Application
-keep class com.odsrm.** { *; }
-keepclassmembers class com.odsrm.** { *; }

# Google Sign In
-keep class com.google.android.gms.auth.api.signin.** { *; }
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.android.gms.**

# Mobile Scanner & ML Kit
-keep class dev.steenbakker.mobile_scanner.** { *; }
-keep class com.google.mlkit.** { *; }
-dontwarn dev.steenbakker.mobile_scanner.**
-dontwarn com.google.mlkit.**

# Image Picker & File Picker
-keep class io.flutter.plugins.imagepicker.** { *; }
-keep class com.mr.flutter.plugin.filepicker.** { *; }
-dontwarn io.flutter.plugins.imagepicker.**
-dontwarn com.mr.flutter.plugin.filepicker.**

# SharedPreferences
-keep class io.flutter.plugins.sharedpreferences.** { *; }

# Supabase & Realtime & Http
-dontwarn okhttp3.**
-dontwarn okio.**
