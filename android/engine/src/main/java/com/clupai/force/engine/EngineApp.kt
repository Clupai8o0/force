package com.clupai.force.engine

import android.app.Application
import android.os.Handler
import android.os.Looper
import com.clupai.force.engine.core.Model
import com.clupai.force.engine.core.ModelName
import com.clupai.force.engine.core.Models
import java.io.File
import java.util.concurrent.Executors

class EngineApp : Application() {
    val keys by lazy { Keys(File(noBackupFilesDir, "keys"), KeystoreLocker()) }
    private val names by lazy { getSharedPreferences("names", MODE_PRIVATE) }
    private val main = Handler(Looper.getMainLooper())
    val desk = Desk(
        read = { Listed.ask(this) },
        models = ::models,
        reads = Executors.newSingleThreadExecutor(),
        asks = Executors.newCachedThreadPool(),
        main = { main.post(it) },
    )

    fun model(name: String): String = names.getString("model.$name", null).orEmpty()

    fun saveModel(name: String, text: String): String {
        val clean = ModelName.clean(text)
        if (clean != model(name)) {
            val edit = names.edit()
            if (clean.isEmpty()) {
                edit.remove("model.$name")
            } else {
                edit.putString("model.$name", clean)
            }
            edit.apply()
            desk.forget()
        }
        return clean
    }

    private fun models(): List<Model> = buildList {
        keys.read("claude")?.let { add(Models.claude(it, model("claude").ifEmpty { ModelName.CLAUDE })) }
        keys.read("gpt")?.let { add(Models.gpt(it, model("gpt").ifEmpty { ModelName.GPT })) }
    }
}
