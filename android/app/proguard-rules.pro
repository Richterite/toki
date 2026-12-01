-keep class com.google.mlkit.** { *; }
-keep class net.jonathanricker.flutter_rust_bridge.** { *; }
-keep class com.sun.jna.** { *; }
-keepclassmembers class * {
    @androidx.annotation.Keep *;
}

-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.korean.**