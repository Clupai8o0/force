package com.clupai.force.engine

import com.clupai.force.engine.core.Server
import com.clupai.force.engine.core.ServerException
import com.clupai.force.engine.core.jsTrim
import java.util.concurrent.Executor

class Door(
    private val server: Server,
    private val save: (String) -> Boolean,
    private val work: Executor,
    private val main: Executor,
) {
    enum class Step { TERMS, MAIL, CODE, DONE }
    enum class Problem { ADDRESS, WAIT, CODE, OLD, DOWN, SAVE }

    var step = Step.TERMS
        private set
    var busy = false
        private set
    var problem: Problem? = null
        private set
    var mail = ""
        private set
    var onChange: () -> Unit = {}

    @Synchronized
    fun agree() {
        if (busy || step != Step.TERMS) {
            return
        }
        step = Step.MAIL
        onChange()
    }

    @Synchronized
    fun send(mail: String) {
        if (busy || step != Step.MAIL || mail.jsTrim().isEmpty()) {
            return
        }
        this.mail = mail.jsTrim()
        code()
    }

    @Synchronized
    fun another() {
        if (busy || step != Step.CODE) {
            return
        }
        code()
    }

    private fun code() {
        val address = mail
        run {
            server.code(address)
            Step.CODE
        }
    }

    @Synchronized
    fun back() {
        if (busy || step != Step.CODE) {
            return
        }
        step = Step.MAIL
        problem = null
        onChange()
    }

    @Synchronized
    fun enter(code: String) {
        if (busy || step != Step.CODE) {
            return
        }
        val clean = code.jsTrim().filterNot { it.isWhitespace() }
        if (clean.isEmpty()) {
            return
        }
        val address = mail
        run(session = true) {
            val token = server.session(address, clean)
            val saved = try {
                save(token)
            } catch (_: Exception) {
                false
            }
            if (!saved) {
                server.leave(token)
                throw CouldNotSave()
            }
            Step.DONE
        }
    }

    private class CouldNotSave : Exception()

    private fun run(session: Boolean = false, call: () -> Step) {
        busy = true
        problem = null
        onChange()
        work.execute {
            var next: Step? = null
            val failed = try {
                next = call()
                null
            } catch (_: CouldNotSave) {
                Problem.SAVE
            } catch (error: Exception) {
                when ((error as? ServerException)?.status) {
                    400 -> Problem.ADDRESS
                    429 -> Problem.WAIT
                    401 -> if (session) Problem.CODE else Problem.DOWN
                    426 -> if (session) Problem.OLD else Problem.DOWN
                    else -> Problem.DOWN
                }
            }
            main.execute {
                synchronized(this) {
                    busy = false
                    problem = failed
                    next?.let { step = it }
                    onChange()
                }
            }
        }
    }
}
