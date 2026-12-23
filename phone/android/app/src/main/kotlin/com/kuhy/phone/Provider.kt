package com.kuhy.phone

import android.content.ContentProviderOperation
import android.content.ContentResolver
import android.database.Cursor
import android.net.Uri
import android.provider.ContactsContract
import io.flutter.plugin.common.MethodCall

/** Android's content providers, row by row. What the rows mean is up to Dart. */
class Provider(private val resolver: ContentResolver) {
    fun query(call: MethodCall): List<Map<String, Any?>> {
        val cursor = resolver.query(
            Uri.parse(call.argument("uri")),
            call.argument<List<String>>("projection")?.toTypedArray(),
            call.argument("selection"),
            call.argument<List<String>>("args")?.toTypedArray(),
            call.argument("sort"),
        ) ?: error("Android returned nothing.")
        return cursor.use {
            val names = it.columnNames
            buildList(it.count) {
                while (cursor.moveToNext()) {
                    add(names.indices.associate { i -> names[i] to value(cursor, i) })
                }
            }
        }
    }

    private fun value(cursor: Cursor, column: Int): Any? = when (cursor.getType(column)) {
        Cursor.FIELD_TYPE_NULL -> null
        Cursor.FIELD_TYPE_INTEGER -> cursor.getLong(column)
        Cursor.FIELD_TYPE_FLOAT -> cursor.getDouble(column)
        Cursor.FIELD_TYPE_BLOB -> cursor.getBlob(column)
        else -> cursor.getString(column)
    }

    fun batch(call: MethodCall): List<String?> {
        val operations = call.argument<List<Map<String, Any?>>>("ops")!!.map(::operation)
        return resolver.applyBatch(call.argument<String>("authority")!!, ArrayList(operations))
            .map { it.uri?.toString() }
    }

    @Suppress("UNCHECKED_CAST")
    private fun operation(op: Map<String, Any?>): ContentProviderOperation {
        val uri = Uri.parse(op["uri"] as String)
        val builder = when (op["type"]) {
            "insert" -> ContentProviderOperation.newInsert(uri)
            "update" -> ContentProviderOperation.newUpdate(uri)
            else -> ContentProviderOperation.newDelete(uri)
        }
        (op["values"] as Map<String, Any?>).forEach { (name, value) -> builder.withValue(name, value) }
        (op["backRefs"] as Map<String, Int>).forEach { (name, index) ->
            builder.withValueBackReference(name, index)
        }
        (op["selection"] as String?)?.let {
            builder.withSelection(it, (op["args"] as List<String>).toTypedArray())
        }
        return builder.build()
    }

    /** Accounts such as messengers list people but take no new contact. */
    fun readOnlyAccountTypes(): List<String> = ContentResolver.getSyncAdapterTypes()
        .filter { it.authority == ContactsContract.AUTHORITY && !it.supportsUploading() }
        .map { it.accountType }
}
