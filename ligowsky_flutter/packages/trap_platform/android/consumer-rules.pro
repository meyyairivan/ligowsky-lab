# R8 rules the app's release build takes from trap_platform (phase A8).
#
# The plugin is created by Flutter's GeneratedPluginRegistrant; ReminderReceiver is named in the plugin's manifest
# and started by the alarm's PendingIntent; KeystoreBox seals the accounts. The package is small, so it is kept
# whole and a release stack trace stays readable.
-keep class com.arthagnanam.ligowsky.trap_platform.** { *; }
