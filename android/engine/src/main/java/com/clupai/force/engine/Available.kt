package com.clupai.force.engine

import com.clupai.force.engine.core.Model
import com.clupai.force.engine.core.ModelName
import com.clupai.force.engine.core.Models
import com.clupai.force.engine.core.Server

internal fun availableModels(keys: Keys, server: Server?, name: (String) -> String): List<Model> {
    return synchronized(keys) {
        // A saved key that cannot be opened just now still keeps the person's words off the server.
        if (keys.has("claude") || keys.has("gpt")) {
            buildList {
                keys.read("claude")?.let { add(Models.claude(it, name("claude").ifEmpty { ModelName.CLAUDE })) }
                keys.read("gpt")?.let { add(Models.gpt(it, name("gpt").ifEmpty { ModelName.GPT })) }
            }
        } else if (server != null) {
            keys.read("server")?.let(server::models).orEmpty()
        } else {
            emptyList()
        }
    }
}
