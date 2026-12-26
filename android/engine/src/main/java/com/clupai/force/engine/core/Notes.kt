package com.clupai.force.engine.core

object Notes {
    fun words(ask: String, why: String?): String? {
        if (why == null || why == "nothing") {
            return null
        }
        val start = if (ask == "talk") "No answer." else "From your record."
        if (why == "no key") {
            return "$start No key yet. Add one in Settings."
        }
        return buildString {
            append(start)
            for (part in why.split(", ")) {
                if (": " !in part) {
                    continue
                }
                val name = when (val provider = part.substringBefore(": ")) {
                    "claude" -> "Claude"
                    "gpt" -> "GPT"
                    else -> provider
                }
                val words = when (part.substringAfter(": ").substringBefore(' ')) {
                    "auth" -> "the key was refused."
                    "pay" -> "the account has no credit."
                    "limit" -> "too many requests just now."
                    "down" -> "couldn't be reached."
                    "timeout" -> "took too long."
                    "refused" -> "wouldn't answer."
                    "cut" -> "ran out of room."
                    "empty" -> "sent back nothing."
                    "check" -> "its words didn't pass the check."
                    else -> "didn't take the request."
                }
                append(" $name: $words")
            }
        }
    }
}
