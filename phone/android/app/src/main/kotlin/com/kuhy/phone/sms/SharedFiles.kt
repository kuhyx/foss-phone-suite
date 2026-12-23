package com.kuhy.phone.sms

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ImageDecoder
import android.net.Uri
import android.provider.OpenableColumns
import java.io.ByteArrayOutputStream
import java.io.FileNotFoundException
import java.io.InputStream

/** Pictures and files on their way into a message or out of one. */
class SharedFiles(private val context: Context) {
    private val resolver = context.contentResolver

    private fun open(uri: Uri): InputStream = try {
        resolver.openAny(uri)
    } catch (_: FileNotFoundException) {
        null
    } catch (_: SecurityException) {
        null
    } ?: throw SmsError("not_found", "The file cannot be read any more. Choose it again.")

    fun info(uri: Uri): Map<String, Any> {
        open(uri).close()
        val (name, size) = runCatching {
            resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE), null, null, null)?.use {
                if (!it.moveToFirst()) return@use null
                it.getString(0) to if (it.isNull(1)) -1L else it.getLong(1)
            }
        }.getOrNull() ?: (null to -1L)
        return mapOf(
            "type" to (resolver.getType(uri) ?: "application/octet-stream"),
            "name" to (name ?: "file"),
            "size" to size,
        )
    }

    /** Null when it is no picture. ImageDecoder turns it upright by itself. */
    fun jpeg(uri: Uri, maxSide: Int, quality: Int): ByteArray? {
        open(uri).close()
        val picture = try {
            ImageDecoder.decodeBitmap(ImageDecoder.createSource(resolver, uri)) { decoder, info, _ ->
                // The painting below cannot use memory of the graphics chip.
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                val scale = maxSide.toFloat() / maxOf(info.size.width, info.size.height)
                if (scale < 1) {
                    decoder.setTargetSize(
                        (info.size.width * scale).toInt().coerceAtLeast(1),
                        (info.size.height * scale).toInt().coerceAtLeast(1),
                    )
                }
            }
        } catch (_: ImageDecoder.DecodeException) {
            return null
        }
        return ByteArrayOutputStream().also {
            onWhite(picture).compress(Bitmap.CompressFormat.JPEG, quality, it)
        }.toByteArray()
    }

    /** JPEG knows no transparency and would make it black. */
    private fun onWhite(picture: Bitmap): Bitmap {
        if (!picture.hasAlpha()) return picture
        val page = Bitmap.createBitmap(picture.width, picture.height, Bitmap.Config.ARGB_8888)
        Canvas(page).apply {
            drawColor(Color.WHITE)
            drawBitmap(picture, 0f, 0f, null)
        }
        return page
    }

    private fun copy(uri: Uri, name: String): Uri {
        val file = MmsFiles.forSharing(context, name)
        open(uri).use { from -> file.outputStream().use(from::copyTo) }
        return MmsFiles.uri(context, file)
    }

    fun shareIntent(text: String?, uri: Uri?, type: String?, name: String?): Intent {
        val send = Intent(Intent.ACTION_SEND)
        if (uri == null) {
            send.setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
        } else {
            val copy = copy(uri, name ?: "file")
            send.setType(type ?: "*/*").putExtra(Intent.EXTRA_STREAM, copy)
            send.clipData = ClipData.newRawUri(name, copy)
            send.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        return Intent.createChooser(send, null)
    }

    fun viewIntent(uri: Uri, type: String, name: String): Intent = Intent(Intent.ACTION_VIEW)
        // Others write text/x-vCard, and Android compares types letter by letter.
        .setDataAndTypeAndNormalize(copy(uri, name), type)
        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)

    companion object {
        fun open(activity: Activity, intent: Intent) = try {
            activity.startActivity(intent)
        } catch (_: ActivityNotFoundException) {
            throw SmsError("failed", "No app on this phone can open it. Install one that can.")
        }
    }
}
