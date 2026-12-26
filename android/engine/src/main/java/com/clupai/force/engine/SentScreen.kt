package com.clupai.force.engine

import android.content.Context
import android.widget.TextView
import com.clupai.force.Ash
import com.clupai.force.SMALL
import com.clupai.force.engine.core.Engine
import com.clupai.force.engine.core.Prompt
import com.clupai.force.label

internal class SentScreen(context: Context, private val desk: Desk) : EnginePage(context) {
    private val line: TextView
    private val week: TextView
    private val month: TextView
    private val talk: TextView

    init {
        title(R.string.what_is_sent)
        put(context.label(context.getText(R.string.sent_help), color = Ash.INK2), top = 4)
        line = part(R.string.sent_line)
        week = part(R.string.last_7_days)
        month = part(R.string.last_28_days)
        talk = part(R.string.sent_talk)
        part(R.string.with_every_message).text = Prompt.rules
    }

    private fun part(name: Int): TextView {
        put(context.label(context.getText(name), bold = true).apply { isAccessibilityHeading = true }, top = 24)
        return context.label("", SMALL, Ash.INK2).also { put(it, top = 6) }
    }

    override fun refresh() {
        val record = (desk.listed as? Listed.Has)?.record
        val nothing = context.getText(R.string.nothing)
        line.text = record?.let { Engine.sent(it, "line") } ?: nothing
        week.text = record?.let { Engine.sent(it, "review", 7) } ?: nothing
        month.text = record?.let { Engine.sent(it, "review", 28) } ?: nothing
        val message = context.getString(R.string.what_you_write)
        // What was said so far is sent again with the next words, so it is shown too.
        talk.text = record?.let { Engine.sent(it, "talk", message = message, said = desk.said) } ?: nothing
    }
}
