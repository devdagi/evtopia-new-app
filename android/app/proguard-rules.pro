# Keep source file and line metadata for deobfuscation in crash reporting.
-keepattributes SourceFile,LineNumberTable,*Annotation*,Signature,EnclosingMethod,InnerClasses

# Preserve Flutter plugin registration and Android embedding classes.
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Keep Firebase and Google Play Services classes.
-keep class com.google.firebase.** { *; }
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.firebase.**
-dontwarn com.google.android.gms.**

# Flutter embedding can reference Play Core deferred component classes when the
# app does not use dynamic feature delivery; suppress those optional references.
-dontwarn com.google.android.play.core.**

# Keep Kotlin metadata used by reflection/serialization in dependencies.
-keep class kotlin.Metadata { *; }
-dontwarn kotlin.**
