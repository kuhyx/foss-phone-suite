package com.kuhy.camera

import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.graphics.ImageDecoder
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.provider.MediaStore.MediaColumns
import java.io.File

const val FOLDER = "DCIM/Camera/"

/** MediaStore and the private files of a capture that is still under review. */
class MediaFiles(private val activity: Activity) : MediaReader(activity) {
    fun values(name: String, video: Boolean) = ContentValues().apply {
        put(MediaColumns.DISPLAY_NAME, name)
        put(MediaColumns.MIME_TYPE, mime(video))
        put(MediaColumns.RELATIVE_PATH, FOLDER)
        put(MediaColumns.DATE_TAKEN, System.currentTimeMillis())
    }

    fun reviewFile(name: String): File {
        val folder = File(activity.cacheDir, "review")
        folder.mkdirs()
        return File(folder, name)
    }

    private fun mime(video: Boolean) = if (video) "video/mp4" else "image/jpeg"

    fun share(uri: String, video: Boolean) {
        val send = Intent(Intent.ACTION_SEND)
            .setType(mime(video))
            .putExtra(Intent.EXTRA_STREAM, Uri.parse(uri))
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        activity.startActivity(Intent.createChooser(send, null))
    }

    fun discard(uri: String) {
        Uri.parse(uri).path?.let { File(it).delete() }
    }

    /** Hands the reviewed shot to the app that asked for it, then closes. */
    fun finishCapture(uri: String?, video: Boolean) {
        val file = uri?.let { Uri.parse(it).path }?.let(::File)
        if (file == null) {
            activity.setResult(Activity.RESULT_CANCELED)
            return activity.finish()
        }
        val target = if (Build.VERSION.SDK_INT >= 33) {
            activity.intent.getParcelableExtra(MediaStore.EXTRA_OUTPUT, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            activity.intent.getParcelableExtra(MediaStore.EXTRA_OUTPUT)
        }
        val answer = Intent()
        val done = runCatching {
            if (target != null) {
                copy(file, target)
            } else if (video) {
                val saved = resolver.insert(collection(true), values(file.name, true))!!
                copy(file, saved)
                answer.setDataAndType(saved, mime(true))
                answer.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            } else {
                // The contract without EXTRA_OUTPUT is a thumbnail in "data". It
                // travels inside the answer, which Android limits to about 500 KB.
                answer.action = "inline-data"
                answer.putExtra("data", decode(ImageDecoder.createSource(file), 256))
            }
        }
        activity.setResult(
            if (done.isSuccess) Activity.RESULT_OK else Activity.RESULT_CANCELED,
            answer,
        )
        file.delete()
        activity.finish()
    }

    private fun copy(file: File, target: Uri) {
        resolver.openOutputStream(target, "wt")!!.use { out ->
            file.inputStream().use { it.copyTo(out) }
        }
    }
}
