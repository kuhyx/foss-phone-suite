package com.kuhy.camera

import android.content.ContentResolver
import android.content.ContentUris
import android.content.Context
import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.media.ExifInterface
import android.media.ThumbnailUtils
import android.net.Uri
import android.provider.MediaStore
import android.provider.MediaStore.MediaColumns
import android.util.Size
import java.io.ByteArrayOutputStream
import java.io.File

/** What only looks at the photos and videos: all that the hidden screen gets. */
open class MediaReader(context: Context) {
    protected val resolver: ContentResolver = context.contentResolver

    fun collection(video: Boolean): Uri = if (video) {
        MediaStore.Video.Media.EXTERNAL_CONTENT_URI
    } else {
        MediaStore.Images.Media.EXTERNAL_CONTENT_URI
    }

    fun item(uri: Uri, name: String, video: Boolean): Map<String, Any> =
        mapOf("uri" to uri.toString(), "name" to name, "video" to video)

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

    protected fun decode(source: ImageDecoder.Source, maxSide: Int): Bitmap =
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
}
