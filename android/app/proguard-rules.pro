# Release builds shrink the app by removing code that looks unused. These rules
# stop it removing or complaining about classes that are only loaded at runtime.

# Face model (TensorFlow Lite). The optional GPU part isn't bundled: don't fail on it.
-keep class org.tensorflow.lite.** { *; }
-dontwarn org.tensorflow.lite.**

# Firebase push notifications
-keep class com.google.firebase.** { *; }
-dontwarn com.google.firebase.**

# Our Android code (alarm sound channel)
-keep class com.kreedum.kreedum_crm.** { *; }
