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

internal class SettingsScreen(context: Context, private val app: EngineApp, sent: () -> Unit) : EnginePage(context) {
    private val claude: KeyRow
    private val gpt: KeyRow
    private val claudeName: EditText
    private val gptName: EditText

    init {
        title(R.string.keys)
        put(context.label(context.getText(R.string.keys_help), color = Ash.INK2), top = 4)
        claude = KeyRow("claude", R.string.claude_key)
        gpt = KeyRow("gpt", R.string.gpt_key)

        title(R.string.models, top = 28)
        claudeName = nameBox("claude", R.string.claude, ModelName.CLAUDE)
        gptName = nameBox("gpt", R.string.gpt, ModelName.GPT)
        put(context.label(context.getText(R.string.models_help), color = Ash.INK2), top = 12)

        title(R.string.what_leaves, top = 28)
        put(context.label(context.getText(R.string.what_leaves_help), color = Ash.INK2), top = 4)
        put(context.quietButton(context.getText(R.string.what_is_sent), sent), top = 4)
    }

    override fun refresh() {
        claude.refresh()
        gpt.refresh()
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
