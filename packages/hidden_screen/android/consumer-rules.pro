# Only the manifest names it, and R8 does not read meta-data.
-keep class * implements com.kuhy.hidden_screen.HiddenApp { <init>(); }
