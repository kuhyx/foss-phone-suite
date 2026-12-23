package com.kuhy.camera

import android.app.Activity
import android.content.ContentUris
import android.content.ContentValues
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.media.ExifInterface
import android.media.ThumbnailUtils
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.provider.MediaStore.MediaColumns
import android.util.Size
import java.io.ByteArrayOutputStream
import java.io.File

const val FOLDER = "DCIM/Camera/"

/** MediaStore and the private files of a capture that is still under review. */
class MediaFiles(private val activity: Activity) {
    private val resolver get() = activity.contentResolver

    fun values(name: String, video: Boolean) = ContentValues().apply {
        put(MediaColumns.DISPLAY_NAME, name)
        put(MediaColumns.MIME_TYPE, mime(video))
        put(MediaColumns.RELATIVE_PATH, FOLDER)
        put(MediaColumns.DATE_TAKEN, System.currentTimeMillis())
    }

    fun collection(video: Boolean): Uri = if (video) {
        MediaStore.Video.Media.EXTERNAL_CONTENT_URI
    } else {
        MediaStore.Images.Media.EXTERNAL_CONTENT_URI
    }

    fun reviewFile(name: String): File {
        val folder = File(activity.cacheDir, "review")
        folder.mkdirs()
        return File(folder, name)
    }

    fun item(uri: Uri, name: String, video: Boolean): Map<String, Any> =
        mapOf("uri" to uri.toString(), "name" to name, "video" to video)

    private fun mime(video: Boolean) = if (video) "video/mp4" else "image/jpeg"

    /** Without a media permission Android returns only this app's own files. */
    fun list(): List<Map<String, Any>> {
        val files = MediaStore.Files.getContentUri("external")
        val type = MediaStore.Files.FileColumns.MEDIA_TYPE
        val image = MediaStore.Files.FileColumns.MEDIA_TYPE_IMAGE
        val video = MediaStore.Files.FileColumns.MEDIA_TYPE_VIDEO
        val found = mutableListOf<Map<String, Any>>()
        resolver.query(
            files,
            arrayOf(MediaColumns._ID, MediaColumns.DISPLAY_NAME, type),
            "${MediaColumns.RELATIVE_PATH}=? AND $type IN ($image,$video)",
            arrayOf(FOLDER),
            "${MediaColumns.DATE_ADDED} DESC, ${MediaColumns._ID} DESC",
        )?.use {
            while (it.moveToNext()) {
                val isVideo = it.getInt(2) == video
                val uri = ContentUris.withAppendedId(collection(isVideo), it.getLong(0))
                found.add(
                    item(uri, it.getString(1), isVideo),
                )
            }
        }
        return found
    }

    fun image(uri: String, maxSide: Int): ByteArray {
        val parsed = Uri.parse(uri)
        val file = parsed.path.takeIf { parsed.scheme == "file" }?.let(::File)
        val isVideo = uri.endsWith(".mp4") || uri.contains("/video/")
        val bitmap = when {
            isVideo && file != null ->
                ThumbnailUtils.createVideoThumbnail(file, Size(maxSide, maxSide), null)
            isVideo -> resolver.loadThumbnail(parsed, Size(maxSide, maxSide), null)
            else -> {
                val source = if (file != null) {
                    ImageDecoder.createSource(file)
                } else {
                    ImageDecoder.createSource(resolver, parsed)
                }
                decode(source, maxSide)
            }
        }
        val out = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.JPEG, 90, out)
        return out.toByteArray()
    }

    private fun decode(source: ImageDecoder.Source, maxSide: Int): Bitmap =
        ImageDecoder.decodeBitmap(source) { decoder, info, _ ->
            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            val longest = maxOf(info.size.width, info.size.height)
            if (longest > maxSide) {
                decoder.setTargetSize(
                    info.size.width * maxSide / longest,
                    info.size.height * maxSide / longest,
                )
            }
        }

    fun details(uri: String): Map<String, Any?>? {
        val parsed = Uri.parse(uri)
        val columns = arrayOf(
            MediaColumns.WIDTH, MediaColumns.HEIGHT, MediaColumns.SIZE,
            MediaColumns.DATE_TAKEN, MediaColumns.DATE_ADDED, MediaColumns.DURATION,
        )
        return resolver.query(parsed, columns, null, null, null)?.use {
            if (!it.moveToFirst()) return null
            var location = false
            if (uri.contains("/images/")) {
                resolver.openInputStream(parsed)?.use { stream ->
                    location = ExifInterface(stream).getLatLong(FloatArray(2))
                }
            }
            mapOf(
                "width" to it.getInt(0),
                "height" to it.getInt(1),
                "bytes" to it.getLong(2),
                "takenAt" to if (it.isNull(3)) it.getLong(4) * 1000 else it.getLong(3),
                "durationMs" to if (it.isNull(5)) null else it.getLong(5),
                "location" to location,
            )
        }
    }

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
