package com.clupai.force.engine

import android.content.Context
import com.clupai.force.engine.core.Record
import org.json.JSONTokener

sealed interface Listed {
    data class Has(val record: Record) : Listed
    data object NoList : Listed
    data object NotFound : Listed
    data object Unreadable : Listed

    companion object {
        fun from(record: String?, error: String?): Listed {
            if (error == "no list") {
                return NoList
            }
            if (error != null || record == null) {
                return Unreadable
            }
            return runCatching { Has(Record.read(JSONTokener(record).nextValue())) }.getOrDefault(Unreadable)
        }

        /** Force reads its files for every call. Only ask on the reader thread. */
        fun ask(context: Context): Listed {
            return try {
                val bundle = context.contentResolver.call("com.clupai.force.record", "record", null, null)
                    ?: return NotFound
                from(bundle.getString("record"), bundle.getString("error"))
            } catch (_: IllegalArgumentException) {
                NotFound
            } catch (_: SecurityException) {
                NotFound
            } catch (_: Exception) {
                Unreadable
            }
        }
    }
}
