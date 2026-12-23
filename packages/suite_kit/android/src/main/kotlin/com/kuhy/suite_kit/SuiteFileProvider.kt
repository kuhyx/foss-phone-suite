package com.kuhy.suite_kit

import android.content.Context
import android.net.Uri
import androidx.core.content.FileProvider
import java.io.File

/** Its own class, so an app may declare another FileProvider next to it. */
class SuiteFileProvider : FileProvider() {
    companion object {
        fun uri(context: Context, file: File): Uri =
            getUriForFile(context, "${context.packageName}.suitefiles", file)
    }
}
