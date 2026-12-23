package com.kuhy.camera

/** Opened over the lock screen; Dart then shows only this session's shots. */
class SecureCameraActivity : MainActivity() {
    override val secure = true
}
