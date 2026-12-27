package com.kuhy.files

import android.content.Context
import android.os.Environment
import android.os.StatFs
import android.os.storage.StorageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kuhy_files/storage")
            .setMethodCallHandler { call, result ->
                if (call.method == "volumes") result.success(volumes(this)) else result.notImplemented()
            }
    }
}

/** The mounted volumes, built-in storage first. */
internal fun volumes(context: Context): List<Map<String, Any>> =
    context.getSystemService(StorageManager::class.java).storageVolumes
        .filter { it.state == Environment.MEDIA_MOUNTED || it.state == Environment.MEDIA_MOUNTED_READ_ONLY }
        .sortedByDescending { it.isPrimary }
        .mapNotNull { volume ->
            val folder = volume.directory ?: return@mapNotNull null
            val stat = StatFs(folder.path)
            mapOf(
                "path" to folder.path,
                "label" to volume.getDescription(context),
                "total" to stat.totalBytes,
                "free" to stat.availableBytes,
            )
        }
