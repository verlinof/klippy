# --- Google ML Kit & Text Recognition ---
-keep class com.google.mlkit.** { *; }
-dontwarn com.google.mlkit.**

# --- Google Play Services & Vision Dependencies ---
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.android.gms.**

# --- Firebase Components (used internally by ML Kit) ---
-keep class com.google.firebase.components.** { *; }
-keep class * implements com.google.firebase.components.ComponentRegistrar { *; }
-dontwarn com.google.firebase.**

# --- Flutter plugin bridge ---
-keep class com.google_mlkit_text_recognition.** { *; }
-dontwarn com.google_mlkit_text_recognition.**

# --- Reflection & annotation safety ---
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod

# pdfbox-android optionally references JP2Decoder for JPEG2000 images;
# Klippy only extracts embedded text from PDF statements.
-dontwarn com.gemalto.jp2.JP2Decoder
