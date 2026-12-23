package com.kuhy.phone

import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import com.kuhy.phone.sms.openAny
import java.io.ByteArrayOutputStream
import java.io.FileNotFoundException

/** Files the user picks, saves or shares. */
class Documents(private val activity: Activity) {
    private val resolver = activity.contentResolver

    fun openIntent(types: List<String>): Intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
        .addCategory(Intent.CATEGORY_OPENABLE)
        .setType("*/*")
        .putExtra(Intent.EXTRA_MIME_TYPES, types.toTypedArray())

    fun saveIntent(name: String, type: String): Intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
        .addCategory(Intent.CATEGORY_OPENABLE)
        .setType(type)
        .putExtra(Intent.EXTRA_TITLE, name)

    fun imageIntent(): Intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
        Intent(MediaStore.ACTION_PICK_IMAGES).setType("image/*")
    } else {
        Intent(Intent.ACTION_GET_CONTENT).addCategory(Intent.CATEGORY_OPENABLE).setType("image/*")
    }

    fun read(uri: Uri): ByteArray =
        (resolver.openAny(uri) ?: error("The file is empty.")).use { it.readBytes() }

    fun readIfThere(uri: Uri): ByteArray? = try {
        read(uri)
    } catch (_: FileNotFoundException) {
        null
    }

    fun write(uri: Uri, bytes: ByteArray): Boolean {
        (resolver.openOutputStream(uri, "wt") ?: error("The file cannot be written."))
            .use { it.write(bytes) }
        return true
    }

    /** The contacts provider takes at most about 1 MB in one go. */
    fun smallJpeg(uri: Uri): ByteArray {
        val source = ImageDecoder.createSource(resolver, uri)
        val bitmap = ImageDecoder.decodeBitmap(source) { decoder, info, _ ->
            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            val scale = MAX_SIDE.toFloat() / maxOf(info.size.width, info.size.height)
            if (scale < 1) {
                decoder.setTargetSize(
                    maxOf(1, (info.size.width * scale).toInt()),
                    maxOf(1, (info.size.height * scale).toInt()),
                )
            }
        }
        return ByteArrayOutputStream().use {
            bitmap.compress(Bitmap.CompressFormat.JPEG, 90, it)
            it.toByteArray()
        }
    }

    fun share(uri: Uri, type: String) {
        val send = Intent(Intent.ACTION_SEND)
            .setType(type)
            .putExtra(Intent.EXTRA_STREAM, uri)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        activity.startActivity(Intent.createChooser(send, null))
    }

    private companion object {
        const val MAX_SIDE = 720
    }
}
