package com.clupai.force

import android.content.ContentProvider
import android.content.ContentValues
import android.content.pm.PackageManager
import android.database.Cursor
import android.net.Uri
import android.os.Binder
import android.os.Bundle
import android.os.Process
import com.clupai.force.core.Moment
import com.clupai.force.core.Store
import java.time.Instant
import java.time.ZoneId
import org.json.JSONArray
import org.json.JSONObject

fun recordText(store: Store, today: String): String {
    val habits = JSONArray()
    for (row in store.record(today)) {
        val item = JSONObject().put("id", row.id).put("name", row.name).put("marks", row.marks)
        if (row.since != null) {
            item.put("since", row.since)
        }
        if (row.ended != null) {
            item.put("ended", row.ended)
        }
        habits.put(item)
    }
    return JSONObject().put("today", today).put("habits", habits).toString()
}

class RecordProvider : ContentProvider() {
    override fun onCreate(): Boolean = true

    override fun call(method: String, arg: String?, extras: Bundle?): Bundle? {
        val app = requireNotNull(context)
        if (app.packageManager.checkSignatures(Binder.getCallingUid(), Process.myUid()) != PackageManager.SIGNATURE_MATCH) {
            throw SecurityException("not Force's")
        }
        if (method != "record") {
            return null
        }
        return Bundle().apply {
            try {
                if (!Store.hasList(app.filesDir)) {
                    putString("error", "no list")
                } else {
                    val store = Store(app.filesDir)
                    val today = Moment.at(Instant.now(), ZoneId.systemDefault(), store.settings.dayStart).day
                    putString("record", recordText(store, today))
                }
            } catch (_: Exception) {
                putString("error", "unreadable")
            }
        }
    }

    override fun query(uri: Uri, projection: Array<out String>?, selection: String?, selectionArgs: Array<out String>?, sortOrder: String?): Cursor? = null
    override fun getType(uri: Uri): String? = null
    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun update(uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<out String>?): Int = 0
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?): Int = 0
}
