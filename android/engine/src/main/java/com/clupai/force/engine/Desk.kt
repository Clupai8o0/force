package com.clupai.force.engine

import com.clupai.force.engine.core.Answer
import com.clupai.force.engine.core.Engine
import com.clupai.force.engine.core.Model
import com.clupai.force.engine.core.Record
import com.clupai.force.engine.core.Turn
import com.clupai.force.engine.core.jsTrim
import java.util.concurrent.Executor

sealed interface Place {
    data object Empty : Place
    data object Asking : Place
    data class Words(val answer: Answer) : Place
}

sealed interface Entry {
    data class Yours(val text: String) : Entry
    data class Back(val answer: Answer) : Entry
}

/** Only the main thread touches the answers, the pending messages and the talk. */
class Desk(
    private val read: () -> Listed,
    private val models: () -> List<Model>,
    private val reads: Executor,
    private val asks: Executor,
    private val main: Executor,
) {
    var onChange: () -> Unit = {}
    var listed: Listed? = null
        private set
    private val record get() = (listed as? Listed.Has)?.record
    private val answers = mutableMapOf<String, Answer>()
    private val pending = mutableSetOf<String>()
    private var generation = 0L
    private val entries = mutableListOf<Entry>()
    val talk: List<Entry> get() = entries
    var talking = false
        private set

    val line: Place get() = place(record?.message(null))

    fun review(span: Int): Place = review(span, record)

    // A read can land while a review is open. Finish the request they tapped, without buying a second one.
    internal fun review(span: Int, at: Record?): Place = place(at?.message(span))

    private fun Record.message(span: Int?): String? =
        if (span == null) Engine.sent(this, "line") else Engine.sent(this, "review", span)

    private fun place(sent: String?): Place {
        if (sent == null) {
            return Place.Empty
        }
        return answers[sent]?.let { Place.Words(it) } ?: Place.Asking
    }

    // Read first. The list in hand may have changed since, and asking about it would be paid for twice.
    fun front() {
        reads.execute {
            val fresh = read()
            main.execute {
                listed = fresh
                onChange()
                look(null)
            }
        }
    }

    fun open(span: Int) {
        look(span)
    }

    fun again(span: Int?) {
        look(span, again = true)
    }

    private fun look(span: Int?, again: Boolean = false) {
        val current = record ?: return
        val sent = current.message(span) ?: return
        if (again) {
            answers.remove(sent)
        }
        want(sent) { available ->
            if (span == null) {
                Engine.line(current, available)
            } else {
                Engine.review(current, span, available)
            }
        }
    }

    private fun want(sent: String, ask: (List<Model>) -> Answer) {
        if (sent in answers || !pending.add(sent)) {
            return
        }
        val started = generation
        onChange()
        asks.execute {
            val answer = ask(models())
            main.execute {
                // After a settings change the same message may already be in flight again.
                if (started == generation) {
                    pending.remove(sent)
                    answers[sent] = answer
                    onChange()
                }
            }
        }
    }

    fun ask(words: String): Boolean {
        val current = record ?: return false
        val message = words.jsTrim()
        if (talking || message.isEmpty()) {
            return false
        }
        val said = entries.mapNotNull { entry ->
            when (entry) {
                is Entry.Yours -> Turn("you", entry.text)
                is Entry.Back -> entry.answer.text?.let { Turn("force", it) }
            }
        }
        entries.add(Entry.Yours(message))
        talking = true
        onChange()
        asks.execute {
            val answer = Engine.talk(current, message, said, models())
            main.execute {
                entries.add(Entry.Back(answer))
                talking = false
                onChange()
            }
        }
        return true
    }

    fun forget() {
        generation++
        answers.clear()
        pending.clear()
        onChange()
    }
}
