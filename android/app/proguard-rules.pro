# Meta Audience Network Proguard/R8 Keep Rules
-dontwarn com.facebook.ads.**
-dontwarn com.facebook.infer.annotation.**
-keep class com.facebook.ads.** { *; }
-keepclassmembers class com.facebook.ads.** { *; }

# Meta AdMob Mediation Adapter Keep Rules
-keep class com.google.ads.mediation.facebook.** { *; }
-dontwarn com.google.ads.mediation.facebook.**

# Gson & flutter_local_notifications R8 / ProGuard Keep Rules
# Preserves generic signatures for TypeToken and prevents ScheduledNotificationBootReceiver crashes
-keepattributes Signature
-keepattributes *Annotation*
-dontwarn sun.misc.**

-keep class * extends com.google.gson.TypeAdapter
-keep class * implements com.google.gson.TypeAdapterFactory
-keep class * implements com.google.gson.JsonSerializer
-keep class * implements com.google.gson.JsonDeserializer

-keepclassmembers,allowobfuscation class * {
  @com.google.gson.annotations.SerializedName <fields>;
}

# Retain generic signatures of TypeToken and its subclasses under R8 Full Mode
-keep,allowobfuscation,allowshrinking class com.google.gson.reflect.TypeToken
-keep,allowobfuscation,allowshrinking class * extends com.google.gson.reflect.TypeToken

# Preserve flutter_local_notifications model classes serialized/deserialized by Gson
-keep class com.dexterous.flutterlocalnotifications.models.** { *; }
