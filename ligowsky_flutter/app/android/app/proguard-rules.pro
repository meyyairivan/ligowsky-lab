# R8 keep rules of the LIGOWSKY app (phase A8). Flutter adds its own (flutter_proguard_rules.pro) and each plugin
# ships consumer rules (packages/trap_audio and packages/trap_platform, android/consumer-rules.pro).
#
# The activity is named in the manifest, so AAPT keeps it anyway; it is kept whole here so a release stack trace
# names its methods (the share, file and beep channels of phases A4 and A6 live in it).
-keep class com.arthagnanam.ligowsky.MainActivity { *; }
