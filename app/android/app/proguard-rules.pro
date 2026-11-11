# ===== F-7: SHIP — R8 keep rules =====
# Google Mobile Ads pulls in WorkManager, whose Room database is created by
# reflection (Class.forName("…WorkDatabase_Impl").newInstance()). R8 stripped
# the generated _Impl constructor, so the release APK crashed at startup with
# "Failed to create an instance of androidx.work.impl.WorkDatabase".
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
