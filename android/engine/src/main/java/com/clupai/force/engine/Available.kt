package com.clupai.force.engine

import com.clupai.force.engine.core.Model
import com.clupai.force.engine.core.ModelName
import com.clupai.force.engine.core.Models

internal fun availableModels(keys: Keys, account: Account?, name: (String) -> String): List<Model> {
    return synchronized(keys) {
        // A saved key that cannot be opened just now still keeps the person's words off the server.
        if (keys.own) {
            buildList {
                keys.read("claude")?.let { add(Models.claude(it, name("claude").ifEmpty { ModelName.CLAUDE })) }
                keys.read("gpt")?.let { add(Models.gpt(it, name("gpt").ifEmpty { ModelName.GPT })) }
            }
        } else {
            account?.models().orEmpty()
        }
    }
}
