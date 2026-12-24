# Clock

Part of foss-phone-suite, see the README one folder up.

Other apps set an alarm with Android's `SET_ALARM`. Asking for one that is
already there (same time, days and label) uses it again. An app whose alarm
moves adds the boolean extra `com.kuhy.clock.extra.REPLACE`: its new alarm
takes the place of every alarm with the same label.
