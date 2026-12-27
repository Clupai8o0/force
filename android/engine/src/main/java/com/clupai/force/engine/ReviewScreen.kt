package com.clupai.force.engine

import android.content.Context
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.LinearLayout
import com.clupai.force.Ash
import com.clupai.force.BODY
import com.clupai.force.SMALL
import com.clupai.force.dp
import com.clupai.force.engine.core.Notes
import com.clupai.force.label
import com.clupai.force.quietButton

internal class ReviewScreen(context: Context, private val app: EngineApp, private val span: Int) : EnginePage(context) {
    private val answer = AnswerView(context, app, "review") { app.desk.again(span) }

    init {
        title(if (span == 7) R.string.last_7_days else R.string.last_28_days)
        put(answer, top = 16)
    }

    // With no review to show, the activity goes back to Today.
    override fun refresh() {
        app.desk.review(span)?.let(answer::show)
    }
}

/** The line, a review and a reply all say where the words came from. */
internal class AnswerView(
    context: Context,
    private val app: EngineApp,
    private val ask: String,
    retry: (() -> Unit)? = null,
) : LinearLayout(context) {
    private val words = context.label("", if (ask == "line") 20f else BODY)
    private val note = context.label("", SMALL)
    private val again = retry?.let { context.quietButton(context.getText(R.string.action_again), it) }

    init {
        orientation = VERTICAL
        words.setLineSpacing(dp(3).toFloat(), 1f)
        addView(words, MATCH_PARENT, WRAP_CONTENT)
        addView(note, LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(6) })
        again?.let { addView(it) }
    }

    fun show(place: Place) {
        val answer = (place as? Place.Words)?.answer
        words.text = when (place) {
            Place.Empty -> context.getText(if (ask == "line") R.string.nothing_today else R.string.no_days)
            Place.Asking -> context.getText(R.string.asking)
            is Place.Words -> place.answer.text
        }
        words.visibility = if (words.text.isEmpty()) GONE else VISIBLE
        words.setTextColor(if (answer == null) Ash.INK2 else Ash.INK)
        val model = answer?.from == "model"
        note.text = if (model) {
            context.getText(if (answer.by == "claude") R.string.claude else R.string.gpt)
        } else {
            Notes.words(ask, answer?.why, server = app.account != null)
        }
        note.setTextColor(if (model) Ash.INK3 else Ash.INK2)
        note.visibility = if (note.text.isEmpty()) GONE else VISIBLE
        val canRetry = answer?.from == "record" && (app.keys.own || app.account?.signedIn == true)
        again?.visibility = if (canRetry) VISIBLE else GONE
    }
}
