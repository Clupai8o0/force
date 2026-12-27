package com.clupai.force.engine

import android.content.Context
import android.text.InputType
import android.view.Gravity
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
    signIn: () -> Unit,
) : EnginePage(context) {
    private val claude: KeyRow
    private val gpt: KeyRow
    private val claudeName: EditText
    private val gptName: EditText
    private val session: Session?

    init {
        session = app.account?.let { Session(it, signIn) }
        title(R.string.keys, top = if (session == null) 0 else 28)
        put(context.label(context.getText(R.string.keys_help), color = Ash.INK2), top = 4)
        claude = KeyRow("claude", R.string.claude_key)
        gpt = KeyRow("gpt", R.string.gpt_key)

        title(R.string.models, top = 28)
        claudeName = nameBox("claude", R.string.claude, ModelName.CLAUDE)
        gptName = nameBox("gpt", R.string.gpt, ModelName.GPT)
        if (session != null) {
            put(context.label(context.getText(R.string.models_with_key), color = Ash.INK2), top = 12)
        }
        put(context.label(context.getText(R.string.models_help), color = Ash.INK2), top = 12)

        title(R.string.what_leaves, top = 28)
        put(context.label(context.getText(if (session == null) R.string.what_leaves_help else R.string.what_leaves_server), color = Ash.INK2), top = 4)
        put(context.quietButton(context.getText(R.string.what_is_sent), sent), top = 4)
    }

    override fun refresh() {
        claude.refresh()
        gpt.refresh()
        session?.refresh()
    }

    // Built once: a press or the screen reader's place would be lost if an answer landing made it again.
    private inner class Session(private val account: Account, signIn: () -> Unit) {
        private val state = context.label("", color = Ash.INK2)
        private val own = context.label(context.getText(R.string.own_key_used), color = Ash.INK2)
        private val open = context.wideButton(context.getText(R.string.sign_in), press = signIn)
        private val out = context.quietButton(context.getText(R.string.sign_out)) { account.end(deleting = false) }
        private val warning = messageLine().apply { setTextColor(Ash.INK2) }
        private val delete = context.quietButton("") {
            if (confirming) {
                account.end(deleting = true)
            } else {
                confirming = true
                about = account.shown
                refresh()
            }
        }
        private val error = messageLine().apply { setTextColor(Ash.INK2) }
        private var confirming = false
        private var about = 0

        init {
            title(R.string.sign_in)
            put(state, top = 4)
            put(own, top = 4)
            put(open, top = 12)
            put(out)
            put(warning, top = 4)
            put(delete)
            put(error, top = 6)
        }

        fun refresh() {
            val here = account.signedIn && !app.desk.signedOut
            // The question was about the sign-in that is gone. The next one is asked about again.
            if (!here || about != account.shown) {
                confirming = false
            }
            state.setText(if (here) R.string.signed_in else if (account.signedIn) R.string.signed_out else R.string.sign_in_help)
            own.visibility = if (here && app.keys.own) VISIBLE else GONE
            open.visibility = if (here) GONE else VISIBLE
            warning.say(if (here && confirming) R.string.delete_account_help else null)
            out.setText(if (account.ending && !account.deleting) R.string.one_moment else R.string.sign_out)
            delete.setText(
                when {
                    account.ending && account.deleting -> R.string.one_moment
                    confirming -> R.string.delete_for_good
                    else -> R.string.delete_account
                },
            )
            for (button in listOf(out, delete)) {
                button.visibility = if (here) VISIBLE else GONE
                button.isEnabled = !account.ending
            }
            error.say(if (here && account.failed) R.string.server_unreachable else null)
        }

        fun left() {
            confirming = false
            account.left()
        }
    }

    fun left() {
        session?.left()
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
