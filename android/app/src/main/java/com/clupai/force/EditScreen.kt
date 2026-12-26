package com.clupai.force

import android.content.Context
import android.text.InputType
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.EditText
import android.widget.LinearLayout
import java.io.IOException

/** The whole list as plain text, so sixteen habits are one paste. */
class EditScreen(context: Context, private val app: ForceApp, private val finished: (saved: Boolean) -> Unit) :
    Page(context) {
    private val message = messageLine()

    /** False when the box is empty only because the list couldn't be read. Saving that would end every habit. */
    private val wasRead = app.store != null
    private val box = EditText(context).apply {
        id = R.id.list_text
        inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE or
            InputType.TYPE_TEXT_FLAG_CAP_SENTENCES or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
        importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_NO
        gravity = Gravity.TOP or Gravity.START
        background = context.round(Ash.BG2)
        setPadding(dp(16), dp(14), dp(16), dp(14))
        setTextSize(TypedValue.COMPLEX_UNIT_SP, BODY)
        setLineSpacing(dp(6).toFloat(), 1f)
        setTextColor(Ash.INK)
        setHintTextColor(Ash.INK3)
        setHint(R.string.edit_hint)
        setText(app.store?.text)
    }

    init {
        add(context.label(context.getText(R.string.edit_title), TITLE, bold = true).apply { isAccessibilityHeading = true })
        val isFirst = app.store?.habits?.none { it.ended == null } == true
        val how = if (isFirst) R.string.edit_subtitle_first else R.string.edit_subtitle
        add(context.label(context.getText(how), color = Ash.INK2), top = 4)
        add(box, top = 16, weight = 1f)
        add(message, top = 12)
        val buttons = LinearLayout(context)
        if (!isFirst) {
            val cancel = context.wideButton(context.getText(R.string.action_cancel)) { finished(false) }
            buttons.addView(cancel, LayoutParams(0, WRAP_CONTENT, 1f).apply { marginEnd = dp(12) })
        }
        val save = context.wideButton(context.getText(R.string.action_save), filled = true, press = ::save)
        buttons.addView(save, LayoutParams(0, WRAP_CONTENT, 1f))
        add(buttons, top = 16)
        if (!wasRead) {
            message.say(R.string.error_read_list)
        }
    }

    private fun save() {
        val store = app.store
        if (store == null || !wasRead) {
            message.say(R.string.error_read_list)
            return
        }
        try {
            store.save(box.text.toString(), app.now().day)
        } catch (_: IOException) {
            message.say(R.string.error_save_list)
            return
        }
        message.say(null)
        finished(true)
    }
}
