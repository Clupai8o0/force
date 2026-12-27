package com.clupai.force.engine

import android.content.Context
import android.text.InputType
import android.view.Gravity
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.EditText
import android.widget.LinearLayout
import com.clupai.force.Ash
import com.clupai.force.TITLE
import com.clupai.force.dp
import com.clupai.force.engine.core.Days
import com.clupai.force.engine.core.ModelName
import com.clupai.force.label
import com.clupai.force.quietButton
import com.clupai.force.wideButton
import java.time.Instant
import java.time.ZoneId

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

    fun opened() {
        app.account?.opened()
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
            warning.text = if (here && confirming) {
                buildList {
                    add(context.getString(R.string.delete_account_help))
                    val standing = account.standing
                    if (standing == null) {
                        add(context.getString(R.string.delete_asks_unknown))
                    } else if (!standing.free) {
                        if (standing.until != null) {
                            add(context.getString(R.string.delete_month))
                        }
                        if (standing.pack > 0) {
                            add(context.getString(if (standing.pack == 1L) R.string.delete_pack_one else R.string.delete_pack, standing.pack))
                        }
                    }
                }.joinToString(" ")
            } else {
                ""
            }
            warning.visibility = if (warning.text.isEmpty()) GONE else VISIBLE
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
            refreshAsks(here)
        }

        fun left() {
            confirming = false
            account.left()
        }

        private val asksTitle = context.label(context.getText(R.string.asks), TITLE, Ash.INK2, bold = true).apply { isAccessibilityHeading = true }
        private val month = context.label("", color = Ash.INK2)
        private val pack = context.label("", color = Ash.INK2)
        private val none = context.label(context.getText(R.string.no_asks), color = Ash.INK2)
        private val help = context.label(context.getText(R.string.asks_help), color = Ash.INK2)
        private val more = context.label(context.getText(R.string.asks_iphone), color = Ash.INK2)
        private val unavailable = context.label(context.getText(R.string.server_unreachable), color = Ash.INK2)
        private val retry = context.quietButton(context.getText(R.string.try_again)) { account.paid() }

        init {
            put(asksTitle, top = 28)
            put(month, top = 4)
            put(pack, top = 4)
            put(none, top = 4)
            put(help, top = 12)
            put(more, top = 12)
            put(unavailable, top = 12)
            put(retry)
        }

        private fun refreshAsks(here: Boolean) {
            val standing = account.standing?.takeIf { here && !it.free }
            val failed = here && account.paidFailed
            asksTitle.visibility = if (standing != null) VISIBLE else GONE
            month.visibility = if (standing?.until != null) VISIBLE else GONE
            if (standing?.until != null) {
                val day = Instant.ofEpochMilli(standing.until).atZone(ZoneId.systemDefault())
                    .toLocalDate().toString()
                month.text = context.getString(if (standing.month == 1L) R.string.month_ask_one else R.string.month_asks, standing.month, Days.short(day))
            }
            pack.visibility = if (standing != null && standing.pack > 0) VISIBLE else GONE
            if (standing != null && standing.pack > 0) {
                pack.text = context.getString(if (standing.pack == 1L) R.string.pack_ask_one else R.string.pack_asks, standing.pack)
            }
            none.visibility = if (standing != null && standing.until == null && standing.pack == 0L) VISIBLE else GONE
            for (view in listOf(help, more)) {
                view.visibility = if (standing != null) VISIBLE else GONE
            }
            unavailable.visibility = if (failed) VISIBLE else GONE
            retry.visibility = unavailable.visibility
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
