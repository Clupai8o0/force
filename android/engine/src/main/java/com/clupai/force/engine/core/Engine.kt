package com.clupai.force.engine.core

data class Answer(val text: String?, val from: String?, val by: String?, val key: String?, val why: String?)

object Engine {
    private val wrongs = setOf("auth", "pay", "limit", "down", "bad", "timeout", "refused", "cut", "empty")

    private fun nothing(key: String?) = Answer(null, null, null, key, "nothing")

    private fun say(
        ask: String,
        user: String,
        facts: String,
        names: List<String>,
        models: List<Model>,
        key: String,
        fallback: String?,
    ): Answer {
        val notes = mutableListOf<String>()
        for (model in models) {
            try {
                var reply = model.ask(Prompt.rules, user)
                var result = Check.check(ask, reply, facts, names)
                if (!result.ok) {
                    reply = model.ask(Prompt.rules, Prompt.again(user, reply, result))
                    result = Check.check(ask, reply, facts, names)
                }
                if (result.ok) {
                    return Answer(reply.jsTrim(), "model", model.name, key, null)
                }
                // Two failed checks end the ask. Only a provider failure tries another model.
                notes.add("${model.name}: check ${result.why}")
                break
            } catch (error: Exception) {
                if (error is ModelException && error.server) {
                    val why = error.why.takeIf { it in setOf("out", "day", "pay", "down", "timeout", "bad") } ?: "bad"
                    notes.add("server: $why")
                    break
                }
                val why = (error as? ModelException)?.why?.takeIf { it in wrongs } ?: "bad"
                notes.add("${model.name}: $why")
                // Called off: nobody else is asked, and the why names only the models that were.
                if (Thread.currentThread().isInterrupted) {
                    break
                }
            }
        }
        val why = if (notes.isEmpty()) "no key" else notes.joinToString(", ")
        return Answer(fallback, if (fallback != null) "record" else null, null, key, why)
    }

    fun line(record: Record, models: List<Model>): Answer {
        val finding = Findings.pick(record) ?: return nothing(null)
        val facts = Findings.lineFacts(record, finding)
        return say(
            "line", Prompt.lineAsk(finding, facts), facts, listOf(finding.name),
            models, finding.key, Fallback.line(record, finding),
        )
    }

    fun review(record: Record, span: Int, models: List<Model>): Answer {
        val key = "review:$span:${record.today}"
        val facts = Findings.reviewRows(record, span) ?: return nothing(key)
        return say(
            "review", Prompt.reviewAsk(facts.text), facts.text, facts.names,
            models, key, facts.text.substringAfter('\n'),
        )
    }

    fun talk(record: Record, message: String, said: List<Turn>, models: List<Model>): Answer {
        val key = "talk:${record.today}"
        if (message.jsTrim().isEmpty()) {
            return nothing(key)
        }
        val facts = Findings.talkRows(record)
        val kept = Prompt.recent(facts.text, said, message)
        // Only the person's own words add numbers and days to the facts.
        val theirs = kept.filter { it.who == "you" }.map { it.text } + message
        val known = (listOf(facts.text) + theirs).joinToString("\n")
        return say("talk", Prompt.talkAsk(facts.text, kept, message), known, facts.names, models, key, null)
    }

    fun sent(
        record: Record,
        ask: String,
        span: Int = 7,
        message: String = "",
        said: List<Turn> = emptyList(),
    ): String? = when (ask) {
        "line" -> Findings.pick(record)?.let { Prompt.lineAsk(it, Findings.lineFacts(record, it)) }
        "review" -> Findings.reviewFacts(record, span)?.let(Prompt::reviewAsk)
        else -> if (message.jsTrim().isEmpty()) {
            null
        } else {
            val facts = Findings.talkFacts(record)
            Prompt.talkAsk(facts, Prompt.recent(facts, said, message), message)
        }
    }
}
