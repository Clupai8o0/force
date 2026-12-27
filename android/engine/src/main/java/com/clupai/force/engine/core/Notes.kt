package com.clupai.force.engine.core

object Notes {
    fun words(ask: String, why: String?, server: Boolean = false): String? {
        if (why == null || why == "nothing") {
            return null
        }
        val start = if (ask == "talk") "No answer." else "From your record."
        if (why == "no key") {
            return if (server) "$start Sign in, or add a key, in Settings." else "$start No key yet. Add one in Settings."
        }
        return buildString {
            append(start)
            for (part in why.split(", ")) {
                if (": " !in part) {
                    continue
                }
                if (part.substringBefore(": ") == "server") {
                    val words = when (part.substringAfter(": ")) {
                        "out" -> "You're signed out. Sign in again in Settings."
                        "day" -> "No more asks for now. There will be more by this time tomorrow."
                        "pay" -> "You have no asks left. See Settings."
                        "down" -> "Couldn't reach Force's server."
                        "timeout" -> "Force's server took too long."
                        else -> "Force's server didn't take the request."
                    }
                    append(" $words")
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
