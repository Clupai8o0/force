package com.clupai.force.engine

import android.content.Context
import android.text.InputType
import android.view.Gravity
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.EditText
import android.widget.LinearLayout
import com.clupai.force.Ash
import com.clupai.force.dp
import com.clupai.force.engine.core.ModelName
import com.clupai.force.label
import com.clupai.force.quietButton
import com.clupai.force.wideButton

internal class SettingsScreen(
    context: Context,
    private val app: EngineApp,
    sent: () -> Unit,
    private val signIn: () -> Unit,
) : EnginePage(context) {
    private val claude: KeyRow
    private val gpt: KeyRow
    private val claudeName: EditText
    private val gptName: EditText
    private val session = LinearLayout(context).apply { orientation = VERTICAL }
    private val sessionError = messageLine().apply { setTextColor(Ash.INK2) }
    private var confirming = false

    init {
        if (app.server != null) {
            title(R.string.sign_in)
            put(session, top = 4)
            put(sessionError, top = 6)
        }
        title(R.string.keys, top = if (app.server == null) 0 else 28)
        put(context.label(context.getText(R.string.keys_help), color = Ash.INK2), top = 4)
        claude = KeyRow("claude", R.string.claude_key)
        gpt = KeyRow("gpt", R.string.gpt_key)

        title(R.string.models, top = 28)
        claudeName = nameBox("claude", R.string.claude, ModelName.CLAUDE)
        gptName = nameBox("gpt", R.string.gpt, ModelName.GPT)
        if (app.server != null) {
            put(context.label(context.getText(R.string.models_with_key), color = Ash.INK2), top = 12)
        }
        put(context.label(context.getText(R.string.models_help), color = Ash.INK2), top = 12)

        title(R.string.what_leaves, top = 28)
        put(context.label(context.getText(if (app.server == null) R.string.what_leaves_help else R.string.what_leaves_server), color = Ash.INK2), top = 4)
        put(context.quietButton(context.getText(R.string.what_is_sent), sent), top = 4)
    }

    override fun refresh() {
        claude.refresh()
        gpt.refresh()
        if (app.server != null) {
            showSession()
        }
    }

    private fun showSession() {
        sessionError.say(if (app.signedIn() && !app.desk.signedOut && app.endFailed) R.string.server_unreachable else null)
        session.removeAllViews()
        fun put(view: android.view.View, top: Int = 0) {
            session.addView(view, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(top) })
        }
        if (!app.signedIn() || app.desk.signedOut) {
            val words = if (app.signedIn()) R.string.signed_out else R.string.sign_in_help
            put(context.label(context.getText(words), color = Ash.INK2))
            put(context.wideButton(context.getText(R.string.sign_in), press = signIn), top = 12)
            return
        }
        put(context.label(context.getText(R.string.signed_in), color = Ash.INK2))
        if (app.ownKey()) {
            put(context.label(context.getText(R.string.own_key_used), color = Ash.INK2), top = 4)
        }
        put(context.quietButton(context.getText(R.string.sign_out)) { app.endSession(false) }.apply { isEnabled = !app.ending })
        if (confirming) {
            put(context.label(context.getText(R.string.delete_account_help), color = Ash.INK2), top = 4)
        }
        put(context.quietButton(context.getText(if (confirming) R.string.delete_for_good else R.string.delete_account)) {
            if (confirming) {
                app.endSession(true)
            } else {
                confirming = true
                showSession()
            }
        }.apply { isEnabled = !app.ending })
    }

    fun left() {
        confirming = false
        saveNames()
    }

    private inner class KeyRow(private val name: String, label: Int) {
        private val key = box(InputType.TYPE_TEXT_VARIATION_PASSWORD).apply {
            contentDescription = context.getText(label)
            maxLines = 1
            setHorizontallyScrolling(true)
        }
        private val save = context.wideButton(context.getText(R.string.action_save), filled = true) { saveKey() }
            .apply { setPadding(dp(16), 0, dp(16), 0) }
        private val saved = context.label(context.getText(R.string.saved), color = Ash.INK2)
        private val remove = context.quietButton(context.getText(R.string.action_remove)) {
            app.keys.remove(name)
            app.desk.forget()
        }
        private val error = messageLine()

        init {
            put(context.label(context.getText(label)), top = 16)
            put(LinearLayout(context).apply {
                gravity = Gravity.CENTER_VERTICAL
                addView(key, LayoutParams(0, WRAP_CONTENT, 1f))
                addView(save, LayoutParams(WRAP_CONTENT, WRAP_CONTENT).apply { marginStart = dp(12) })
                addView(saved, LayoutParams(0, WRAP_CONTENT, 1f))
                addView(remove)
            }, top = 6)
            put(error, top = 6)
        }

        fun refresh() {
            val has = app.keys.has(name)
            key.visibility = if (has) GONE else VISIBLE
            save.visibility = key.visibility
            saved.visibility = if (has) VISIBLE else GONE
            remove.visibility = saved.visibility
        }

        private fun saveKey() {
            val text = key.text.toString()
            if (text.isBlank()) {
                return
            }
            if (!app.keys.save(name, text)) {
                error.say(R.string.save_failed)
                return
            }
            // Replace the editable too, so Undo can't bring a saved key back after Remove.
            key.setText("")
            error.say(null)
            app.desk.forget()
        }
    }

    private fun nameBox(name: String, label: Int, default: String): EditText {
        put(context.label(context.getText(label)), top = 16)
        val field = box(InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD).apply {
            contentDescription = context.getText(label)
            hint = default
            maxLines = 1
            setHorizontallyScrolling(true)
            setText(app.model(name))
            setOnFocusChangeListener { _, focused ->
                if (!focused) {
                    saveName(name, this)
                }
            }
        }
        put(field, top = 6)
        return field
    }

    private fun saveName(name: String, field: EditText) {
        val typed = field.text.toString()
        val saved = app.saveModel(name, typed)
        if (typed != saved) {
            field.setText(saved)
        }
    }

    fun saveNames() {
        saveName("claude", claudeName)
        saveName("gpt", gptName)
    }
}
