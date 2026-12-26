package com.clupai.force.engine

import android.content.Context
import com.clupai.force.engine.core.Record
import org.json.JSONTokener
import java.time.LocalDate
import java.time.LocalDateTime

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
            return ask {
                context.contentResolver.call("com.clupai.force.record", "record", null, null)?.let {
                    it.getString("record") to it.getString("error")
                }
            }
        }

        internal fun ask(read: () -> Pair<String?, String?>?): Listed {
            return try {
                val answer = read() ?: return NotFound
                from(answer.first, answer.second)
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

/** The day by Force's usual start of day, 04:00, for when there is no record to say which day it is on. */
internal fun usualDay(clock: LocalDateTime): LocalDate = clock.minusHours(4).toLocalDate()
