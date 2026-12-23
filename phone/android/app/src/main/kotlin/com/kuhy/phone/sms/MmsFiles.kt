package com.kuhy.phone.sms

import android.content.Context
import android.net.Uri
import androidx.core.content.FileProvider
import java.io.File

/** Lends files of this app to Android's MMS service and to other apps. */
class SmsFileProvider : FileProvider()

object MmsFiles {
    private const val DAY = 24 * 60 * 60 * 1000L

    private fun folder(context: Context, name: String) = File(context.cacheDir, "sms/$name").apply { mkdirs() }

    /** Where an encoded message lies while the MMS service sends or fills it. */
    fun create(context: Context, name: String): File = File(folder(context, "mms"), name)

    /** Where a copy for another app goes. The name can come from a stranger. */
    fun forSharing(context: Context, name: String): File {
        val safe = name.map { if (it.isLetterOrDigit() || it in "._- ") it else '_' }.joinToString("").trimStart('.')
        val own = File(folder(context, "shared"), System.nanoTime().toString()).apply { mkdirs() }
        return File(own, safe.takeLast(100).ifBlank { "file" })
    }

    /** Nobody tells when another app is done with a file. */
    fun dropOld(context: Context) = listOf("mms", "shared")
        .flatMap { folder(context, it).listFiles().orEmpty().toList() }
        .filter { it.lastModified() < System.currentTimeMillis() - DAY }
        .forEach { it.deleteRecursively() }

    fun uri(context: Context, file: File): Uri =
        FileProvider.getUriForFile(context, "${context.packageName}.sms.files", file)
}
