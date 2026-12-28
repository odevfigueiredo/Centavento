# Scheduled notifications deserialize Gson TypeToken data when Android boots.
-keepattributes Signature,*Annotation*
-keep,allowobfuscation,allowshrinking class com.google.gson.reflect.TypeToken
-keep,allowobfuscation,allowshrinking class * extends com.google.gson.reflect.TypeToken
-keepclassmembers class com.dexterous.flutterlocalnotifications.models.** {
    <fields>;
}
