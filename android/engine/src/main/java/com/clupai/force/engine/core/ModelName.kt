package com.clupai.force.engine.core

object ModelName {
    const val CLAUDE = "claude-opus-5-6"
    const val GPT = "gpt-6.3-astra"

    fun clean(text: String): String = text.filter {
        it in 'A'..'Z' || it in 'a'..'z' || it in '0'..'9' || it in "._:/-"
    }.take(64)
}
