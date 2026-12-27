package com.clupai.force.engine

import com.clupai.force.engine.core.Answer
import com.clupai.force.engine.core.Engine
import com.clupai.force.engine.core.Model
import com.clupai.force.engine.core.ModelException
import com.clupai.force.engine.core.Record
import com.clupai.force.engine.core.Turn
import com.clupai.force.engine.core.jsTrim
import java.util.concurrent.Executor
import java.util.concurrent.atomic.AtomicLong

sealed interface Place {
    data object Empty : Place
    data object Asking : Place
    data class Words(val answer: Answer) : Place
}

sealed interface Entry {
    data class Yours(val text: String) : Entry
    data class Back(val answer: Answer) : Entry
}

/** Only the main thread touches the answers, the pending messages, the reviews and the talk. */
class Desk(
    private val read: () -> Listed,
    private val models: () -> List<Model>,
    private val reads: Executor,
    private val asks: Executor,
    private val main: Executor,
) {
    var onChange: () -> Unit = {}
    var onRest: () -> Unit = {}
    var listed: Listed? = null
        private set
    private var reading = 0
    private val answers = mutableMapOf<String, Answer>()
    private val pending = mutableSetOf<String>()
    @Volatile
    private var generation = 0L

    // The list each open review is about, by its span, and the reviews whose list is being read.
    private val reviews = mutableMapOf<Int, Record>()
    private val opening = mutableSetOf<Int>()

    // How many times the app has left the front. The asking threads read it.
    private val aways = AtomicLong()
    private val entries = mutableListOf<Entry>()
    val talk: List<Entry> get() = entries
    var talking = false
        private set

    /** The server's last word was that nobody is signed in. Only for as long as this is open (D49). */
    var signedOut = false
        private set

    // From the tap to the answer, the read of the list included.
    val busy: Boolean get() = reading > 0 || pending.isNotEmpty() || talking

    val line: Place get() = place((listed as? Listed.Has)?.record?.message(null))

    /**
     * The review that was tapped, about the list read at that tap. A list read later does not change it.
     * Null when there is none: nothing was tapped, or there was no list to review.
     */
    fun review(span: Int): Place? {
        if (span in opening) {
            return Place.Asking
        }
        return reviews[span]?.let { place(it.message(span)) }
    }

    /** The talk so far, as a model is given it again with the next words. */
    val said: List<Turn>
        get() = entries.mapNotNull { entry ->
            when (entry) {
                is Entry.Yours -> Turn("you", entry.text)
                is Entry.Back -> entry.answer.text?.let { Turn("force", it) }
            }
        }

    private fun Record.message(span: Int?): String? =
        if (span == null) Engine.sent(this, "line") else Engine.sent(this, "review", span)

    private fun place(sent: String?): Place {
        if (sent == null) {
            return Place.Empty
        }
        return answers[sent]?.let { Place.Words(it) } ?: Place.Asking
    }

    // Every ask reads first. The list in hand may have changed since, and asking about it would be paid for twice.
    // An ask starts here, so this is where leaving is counted from: the app can leave while the list is read.
    private fun fresh(then: (Record?, Long) -> Unit) {
        reading++
        val left = aways.get()
        reads.execute {
            val now = read()
            main.execute {
                reading--
                listed = now
                then((now as? Listed.Has)?.record, left)
                onChange()
                rest()
            }
        }
    }

    fun front() {
        fresh { now, left ->
            if (now != null) {
                want(now, null, left)
            }
        }
    }

    /** Only a line held for lack of asks is asked again when asks become available. */
    fun paid(hasAsks: Boolean, out: Boolean = false) {
        if (out) {
            signedOut = true
            onChange()
        }
        if (!hasAsks) {
            return
        }
        if (answers.entries.removeAll { (_, answer) -> answer.why == "server: pay" && answer.key?.startsWith("review:") == false }) {
            front()
        }
    }

    /** A review was tapped. With no list to read there is no review, and nobody is asked. */
    fun open(span: Int) {
        look(span, again = false)
    }

    /** `Ask again` drops the answer it stands under, and no other. A list that changed since is another message. */
    fun again(span: Int?) {
        if (span != null) {
            look(span, again = true)
            return
        }
        val shown = (listed as? Listed.Has)?.record?.message(null)
        fresh { now, left ->
            if (now != null) {
                want(now, null, left, drop = shown)
            }
        }
    }

    private fun look(span: Int, again: Boolean) {
        val shown = if (again) reviews[span]?.message(span) else null
        opening.add(span)
        onChange()
        fresh { now, left ->
            opening.remove(span)
            if (now == null) {
                reviews.remove(span)
            } else {
                reviews[span] = now
                want(now, span, left, drop = shown)
            }
        }
    }

    private fun want(about: Record, span: Int?, left: Long, drop: String? = null) {
        val sent = about.message(span) ?: return
        if (sent == drop) {
            answers.remove(sent)
        }
        // "No key" asked nobody, so it is never the last word: a key the phone could not open then may open now.
        val inHand = answers[sent]?.let { it.why != "no key" } ?: false
        if (inHand || !pending.add(sent)) {
            return
        }
        val started = generation
        asks.execute {
            // The settings changed before this ask began. Its answer would be dropped, so nobody is asked.
            if (started != generation) {
                main.execute { rest() }
                return@execute
            }
            val (answer, server) = calledOffAfter(left, started) { available ->
                if (span == null) {
                    Engine.line(about, available)
                } else {
                    Engine.review(about, span, available)
                }
            }
            main.execute {
                // After a settings change the same message may already be in flight again.
                if (started == generation) {
                    pending.remove(sent)
                    answers[sent] = answer
                    heard(answer, server)
                    onChange()
                }
                rest()
            }
        }
    }

    /** True when the words were taken. `sent` runs once they are on their way: until then the box keeps them. */
    fun ask(words: String, sent: () -> Unit = {}): Boolean {
        val message = words.jsTrim()
        if (talking || message.isEmpty() || listed !is Listed.Has) {
            return false
        }
        talking = true
        onChange()
        // From the tap: words written for one key or sign-in never go by another.
        val started = generation
        fresh { now, left ->
            if (now == null) {
                // The list went while they wrote. Today says why, and nothing was sent.
                talking = false
                return@fresh
            }
            val earlier = said
            entries.add(Entry.Yours(message))
            sent()
            asks.execute {
                val (answer, server) = calledOffAfter(left, started) { available -> Engine.talk(now, message, earlier, available) }
                main.execute {
                    entries.add(Entry.Back(answer))
                    talking = false
                    // Signed in again since, an old no is not about this sign-in.
                    if (started == generation) {
                        heard(answer, server)
                    }
                    onChange()
                    rest()
                }
            }
            // Today is showing, so a list that changed gets its line as it would on coming to the front.
            want(now, null, left)
        }
        return true
    }

    // An answer that came with the person's own key says nothing about the sign-in. One through the server does,
    // whether its words passed the check or not: the server let this phone in.
    private fun heard(answer: Answer, server: Boolean) {
        val why = answer.why.orEmpty().split(", ")
        if ("server: out" in why) {
            signedOut = true
        } else if (server && (answer.from == "model" || why.any { ": check " in it })) {
            signedOut = false
        }
    }

    /** The app left the front. An ask under way goes on, but a model that fails from now is the last one asked. */
    fun away() {
        aways.incrementAndGet()
    }

    // A call the phone cut short looks like a model that is down. The next model would be paid for an
    // answer nobody is looking at, so the ask is called off, and the engine asks nobody else.
    // So is an ask from before a settings change, second try and next model alike: nothing more is sent for it.
    // With the answer comes whether it was asked for through the server.
    private fun calledOffAfter(left: Long, started: Long, ask: (List<Model>) -> Answer): Pair<Answer, Boolean> {
        val available = models().map { model ->
            Model(model.name, model.server) { system, user ->
                if (started != generation) {
                    Thread.currentThread().interrupt()
                    throw ModelException("timeout", model.server)
                }
                try {
                    model.ask(system, user)
                } catch (error: Exception) {
                    if (aways.get() != left) {
                        Thread.currentThread().interrupt()
                    }
                    throw error
                }
            }
        }
        return try {
            ask(available) to available.any { it.server }
        } finally {
            // The mark is this ask's alone. The thread goes on to other asks.
            Thread.interrupted()
        }
    }

    /** The settings changed. What the server last said of the sign-in stands, unless that is what changed. */
    fun forget(account: Boolean = false) {
        generation++
        answers.clear()
        pending.clear()
        reviews.clear()
        if (account) {
            signedOut = false
        }
        onChange()
        rest()
    }

    private fun rest() {
        if (!busy) {
            onRest()
        }
    }
}
