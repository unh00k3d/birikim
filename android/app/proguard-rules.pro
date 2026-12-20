# shared_preferences_android calls its Kotlin API through JNI, looking classes
# and methods up by name at run time. R8 can't see those lookups, so keep the
# plugin and the Kotlin runtime classes the bridge loads.
-keep class io.flutter.plugins.sharedpreferences.** { *; }
-keep class kotlin.** { *; }
-keep class kotlinx.coroutines.** { *; }
-keep class com.github.dart_lang.jni.** { *; }
