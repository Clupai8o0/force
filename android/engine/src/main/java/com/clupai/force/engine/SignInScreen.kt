package com.clupai.force.engine

import android.content.Context
import android.text.InputType
import android.view.View
import com.clupai.force.Ash
import com.clupai.force.TITLE
import com.clupai.force.label
import com.clupai.force.quietButton
import com.clupai.force.wideButton

internal class SignInScreen(context: Context, private val door: Door, private val done: () -> Unit) : EnginePage(context) {
    private val before = mutableListOf<View>()
    private val address = mutableListOf<View>()
    private val code = mutableListOf<View>()
    // Each step takes the last one's button away, so the screen reader is told what stands there now.
    private val heading = context.label("", TITLE, bold = true).apply {
        isAccessibilityHeading = true
        accessibilityLiveRegion = ACCESSIBILITY_LIVE_REGION_POLITE
    }
    private val help = messageLine().apply { setTextColor(Ash.INK2) }
    private val mail = box(InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS).apply {
        setHint(R.string.email_address)
        contentDescription = context.getText(R.string.email_address)
        maxLines = 1
        setHorizontallyScrolling(true)
    }
    private val digits = box(0).apply {
        inputType = InputType.TYPE_CLASS_NUMBER
        setHint(R.string.code)
        contentDescription = context.getText(R.string.code)
        maxLines = 1
        setHorizontallyScrolling(true)
    }
    private val agree = context.wideButton(context.getText(R.string.i_agree), filled = true) { door.agree() }
    private val send = context.wideButton(context.getText(R.string.send_code), filled = true) {
        resending = false
        door.send(mail.text.toString())
    }
    private val enter = context.wideButton(context.getText(R.string.sign_in), filled = true) {
        resending = false
        door.enter(digits.text.toString())
    }
    private val another = context.quietButton(context.getText(R.string.send_another)) {
        resending = true
        door.another()
    }
    private val back = context.quietButton(context.getText(R.string.another_address)) { door.back() }
    private val problem = messageLine().apply { setTextColor(Ash.INK2) }
    private var resending = false
    private var shown: Door.Step? = null

    init {
        put(heading)
        for ((name, words) in listOf(
            R.string.what_is_sent to R.string.sign_in_sent,
            R.string.where_it_goes to R.string.sign_in_where,
            R.string.what_is_kept to R.string.sign_in_kept,
            R.string.stopping to R.string.sign_in_stopping,
        )) {
            val label = context.label(context.getText(name)).apply { isAccessibilityHeading = true }
            val help = context.label(context.getText(words), color = Ash.INK2)
            put(label, top = 20)
            put(help, top = 4)
            before.add(label)
            before.add(help)
        }
        put(agree, top = 20)
        before.add(agree)
        put(mail, top = 20)
        put(send, top = 12)
        address.addAll(listOf(mail, send))
        put(help, top = 20)
        put(digits, top = 16)
        put(enter, top = 12)
        put(problem, top = 6)
        put(another, top = 8)
        put(back)
        code.addAll(listOf(digits, enter, another, back))
        door.onChange = { refresh() }
    }

    override fun refresh() {
        if (door.step == Door.Step.DONE) {
            done()
            return
        }
        for ((views, step) in listOf(before to Door.Step.TERMS, address to Door.Step.MAIL, code to Door.Step.CODE)) {
            for (view in views) {
                view.visibility = if (door.step == step) VISIBLE else GONE
                view.isEnabled = !door.busy
            }
        }
        if (shown != door.step) {
            heading.setText(if (door.step == Door.Step.TERMS) R.string.before_sign_in else R.string.sign_in)
            help.say(if (door.step == Door.Step.CODE) R.string.code_help else null)
            digits.text.clear()
            mail.setText(door.mail)
            // Back from the code, the heading says what it said before, so nothing would be read out.
            if (door.step == Door.Step.MAIL) {
                mail.requestFocus()
            }
            shown = door.step
        }
        send.setText(R.string.send_code)
        enter.setText(R.string.sign_in)
        another.setText(R.string.send_another)
        if (door.busy) {
            val working = if (resending) another else if (door.step == Door.Step.MAIL) send else enter
            working.setText(R.string.one_moment)
        }
        problem.say(when (door.problem) {
            Door.Problem.ADDRESS -> R.string.bad_address
            Door.Problem.WAIT -> R.string.sign_in_wait
            Door.Problem.CODE -> R.string.bad_code
            Door.Problem.OLD -> R.string.sign_in_old
            Door.Problem.DOWN -> R.string.server_unreachable
            Door.Problem.SAVE -> R.string.sign_in_save_failed
            null -> null
        })
    }

    fun left() {
        door.onChange = {}
    }
}
