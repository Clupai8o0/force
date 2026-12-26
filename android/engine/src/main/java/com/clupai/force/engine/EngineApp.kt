package com.clupai.force.engine

import android.app.Application
import android.app.ForegroundServiceStartNotAllowedException
import android.content.Intent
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

    // Whether a screen is at the front, and the service holding an ask while none is (D44). `hold` is only
    // ever a service that has shown its notice and has not been told to stop.
    private var front = false
    internal var hold: Hold? = null
    internal val holding get() = !front && desk.busy

    val desk = Desk(
        read = { Listed.ask(this) },
        models = ::models,
        reads = Executors.newSingleThreadExecutor(),
        asks = Executors.newCachedThreadPool(),
        main = { main.post(it) },
    ).apply {
        onRest = { hold?.end() }
    }

    /** A screen is at the front again. Nothing is left to hold: the person is looking. */
    fun came() {
        front = true
        hold?.end()
    }

    /** The app left the front. An ask under way is held until it lands. */
    fun left() {
        front = false
        desk.away()
        // One hold is enough. Asked for again while it stands, Android would wait for its notice a second time.
        if (desk.busy && hold == null) {
            try {
                startForegroundService(Intent(this, Hold::class.java))
            } catch (_: ForegroundServiceStartNotAllowedException) {
                // Android said no, and the ask goes on unheld as it did before D44.
            }
        }
    }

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
