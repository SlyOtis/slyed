package no.slytech.slyed

import android.os.SystemClock
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.Color
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

class Talk {
    val drafts = mutableStateMapOf<String, String>()
    var asking by mutableStateOf("")
    var pending by mutableStateOf("")
    var sent by mutableStateOf("")
    var turns by mutableStateOf(emptyList<Turn>())
    var listed by mutableStateOf(false)
    var unserved by mutableStateOf(false)
    var note by mutableStateOf("")
    val replies = mutableStateMapOf<String, Reply>()
    val spent = mutableStateMapOf<String, Spent>()
    val refused = mutableStateMapOf<String, String>()
    val undoing = mutableStateMapOf<String, Boolean>()
    val lost = mutableSetOf<String>()
    var told by mutableStateOf("")
    var tint by mutableStateOf(Ink.dim)
    var running by mutableStateOf("")
    var sending by mutableStateOf(false)
    var stopped by mutableStateOf(false)
}

data class Reply(val text: String, val next: Int, val done: Boolean)

data class Spent(val into: Long, val outof: Long)

data class Block(val tool: Boolean, val text: String)

class Tape {
    val blocks = mutableStateListOf<Block>()
    var draft by mutableStateOf("")
    var note by mutableStateOf("")
    var read by mutableStateOf(false)
    var gone by mutableStateOf(false)
    var sending by mutableStateOf(false)
    var next = 0

    fun take(line: String) {
        val tool = line.startsWith("· ")
        val last = blocks.lastOrNull()
        when {
            !tool && last != null && !last.tool -> blocks[blocks.lastIndex] = Block(false, "${last.text}\n$line")
            tool || line.isNotBlank() -> blocks.add(Block(tool, line))
        }
    }
}

private const val MOST = 40_000

data class Page(val text: String, val state: String, val tint: Color)

class Desk(val link: Link, private val out: () -> Unit) {
    private val scope = MainScope()
    var machine by mutableStateOf<Machine?>(null)
        private set
    var fault by mutableStateOf("")
        private set
    val boards = mutableStateMapOf<String, Board>()
    val faults = mutableStateMapOf<String, String>()
    val questions = mutableStateMapOf<String, List<Question>>()
    val unserved = mutableStateMapOf<String, Boolean>()
    val pages = mutableStateMapOf<String, Page>()
    private val sent = mutableStateMapOf<Pair<String, String>, Boolean>()
    private val asked = HashMap<String, Long>()
    private val talks = HashMap<String, Talk>()
    val sessions = mutableStateMapOf<String, List<Session>>()
    val mute = mutableStateMapOf<String, Boolean>()
    val notes = mutableStateMapOf<String, String>()
    private val tapes = HashMap<String, Tape>()

    fun close() = scope.cancel()

    fun talk(root: String): Talk = talks.getOrPut(root) { Talk() }

    fun tape(id: String): Tape = tapes.getOrPut(id) { Tape() }

    fun waiting(root: String, id: String): Boolean = sent[root to id] == true

    fun open(root: String): Int = questions[root]?.count { !waiting(root, it.id) } ?: 0

    fun why(error: Throwable): String = if (error is Refused) error.message ?: "" else "the machine does not answer"

    suspend fun <T> attempt(work: suspend () -> T): Result<T> = try {
        Result.success(work())
    } catch (cancelled: CancellationException) {
        throw cancelled
    } catch (error: Exception) {
        if (error is Refused && error.code == 401) out()
        Result.failure(error)
    }

    suspend fun look() {
        attempt { link.state() }
            .onSuccess { now ->
                machine = now
                fault = ""
                now.tunnel?.let(link::learn)
            }
            .onFailure { fault = if (it is Refused && it.code != 429) why(it) else "" }
    }

    suspend fun ask(root: String, age: Long) {
        val now = SystemClock.elapsedRealtime()
        if (asked[root]?.let { now - it < age } == true) return
        asked[root] = now
        attempt { link.questions(root) }
            .onSuccess { list ->
                unserved.remove(root)
                questions[root] = list
                val ids = list.map { it.id }.toSet()
                sent.keys.filter { it.first == root && it.second !in ids }.forEach { sent.remove(it) }
            }
            .onFailure {
                if (it is Refused && it.code == 404) {
                    unserved[root] = true
                    questions.remove(root)
                }
            }
    }

    fun answer(root: String, id: String, text: String, failed: (String) -> Unit) {
        sent[root to id] = true
        scope.launch {
            attempt { link.answer(root, id, text) }
                .onSuccess {
                    asked.remove(root)
                    ask(root, 0)
                }
                .onFailure {
                    sent.remove(root to id)
                    failed(why(it))
                }
        }
    }

    suspend fun survey(root: String) {
        attempt { link.board(root) }
            .onSuccess {
                boards[root] = it
                faults.remove(root)
            }
            .onFailure {
                faults[root] = when {
                    it !is Refused || it.code == 429 -> ""
                    it.code == 404 -> "this Mac does not serve the board yet"
                    else -> why(it)
                }
            }
    }

    fun show(root: String, name: String, args: List<String>): Job {
        val at = "$root\n$name"
        val before = pages[at]?.text ?: ""
        pages[at] = Page(before, "reading", Ink.busy)
        return scope.launch {
            attempt { link.cli(root, args) }
                .onSuccess { pages[at] = Page(it.out.trimEnd(), if (it.code == 0) "read" else "exit ${it.code}", if (it.code == 0) Ink.good else Ink.warn) }
                .onFailure { pages[at] = Page(before, why(it), Ink.bad) }
        }
    }

    fun send(root: String, key: String, resume: String = "", fork: Boolean = false) {
        val talk = talk(root)
        val asking = talk.drafts[key].orEmpty().trim()
        if (asking.isEmpty() || talk.sending) return
        talk.drafts.remove(key)
        talk.asking = asking
        talk.pending = key
        talk.stopped = false
        talk.sending = true
        talk.told = "working"
        talk.tint = Ink.busy
        scope.launch {
            attempt { link.prompt(root, asking, resume, fork) }
                .onSuccess {
                    val session = if (fork) "" else talk.turns.firstOrNull { one -> one.id == resume }?.session.orEmpty()
                    talk.turns = listOf(Turn(it, asking, "", false, 0, session, 0.0, false, 0)) + talk.turns.filter { one -> one.id != it }
                    talk.running = it
                    if (session.isEmpty()) talk.sent = it
                }
                .onFailure {
                    if (talk.drafts[key].isNullOrEmpty()) talk.drafts[key] = asking
                    talk.told = why(it)
                    talk.tint = Ink.bad
                }
            talk.sending = false
        }
    }

    fun stop(root: String) {
        val talk = talk(root)
        val id = talk.running
        talk.stopped = true
        talk.told = "stopping"
        talk.tint = Ink.warn
        scope.launch {
            attempt { link.stop(id) }.onFailure {
                if (talk.running != id) return@onFailure
                talk.stopped = false
                talk.told = why(it)
                talk.tint = Ink.bad
            }
        }
    }

    suspend fun follow(root: String) {
        val talk = talk(root)
        val id = talk.running
        val from = talk.replies[id]?.next ?: 0
        attempt { link.prompted(id, from) }
            .onSuccess {
                if (talk.running != id) return@onSuccess
                take(talk, id, from, it)
                talk.told = when {
                    !it.done -> if (talk.stopped) "stopping" else "working"
                    talk.stopped -> "stopped"
                    it.code == 0 -> "done"
                    else -> "exit ${it.code}"
                }
                talk.tint = when {
                    talk.stopped -> Ink.warn
                    !it.done -> Ink.busy
                    it.code == 0 -> Ink.good
                    else -> Ink.bad
                }
                if (it.done) talk.running = ""
            }
            .onFailure {
                if (it is Refused && it.code == 404) {
                    talk.told = why(it)
                    talk.tint = Ink.bad
                    talk.lost.add(id)
                    talk.running = ""
                }
            }
    }

    private fun take(talk: Talk, id: String, from: Int, got: Prompted) {
        val had = talk.replies[id]
        if ((had?.next ?: 0) != from) return
        talk.replies[id] = Reply((had?.text.orEmpty() + got.out).takeLast(MOST), got.next, got.done)
        if (got.into >= 0) talk.spent[id] = Spent(got.into, got.outof)
        talk.turns = talk.turns.map {
            if (it.id != id) it else it.copy(
                done = got.done,
                code = got.code,
                session = got.session.ifEmpty { it.session },
                cost = if (got.cost > 0) got.cost else it.cost,
                undone = it.undone || got.undone,
                files = if (got.files >= 0) got.files else it.files,
            )
        }
    }

    suspend fun read(root: String, id: String) {
        val talk = talk(root)
        if (talk.replies[id]?.done == true) return
        val from = talk.replies[id]?.next ?: 0
        attempt { link.prompted(id, from) }.onSuccess { take(talk, id, from, it) }
    }

    suspend fun recall(root: String): Boolean {
        val talk = talk(root)
        attempt { link.prompts(root) }
            .onSuccess { list ->
                talk.unserved = false
                talk.listed = true
                talk.note = ""
                val known = talk.turns.associateBy { it.id }
                val read = list.map { it.copy(done = it.done || talk.replies[it.id]?.done == true, undone = it.undone || known[it.id]?.undone == true, session = it.session.ifEmpty { known[it.id]?.session.orEmpty() }) }
                talk.turns = talk.turns.filter { mine -> mine.id == talk.running && read.none { it.id == mine.id } } + read
                if (talk.running.isEmpty() && !talk.sending) {
                    read.firstOrNull { !it.done && it.id !in talk.lost }?.let {
                        talk.stopped = false
                        talk.told = "working"
                        talk.tint = Ink.busy
                        talk.running = it.id
                    }
                }
            }
            .onFailure {
                if (it is Refused && it.code == 404) talk.unserved = true else talk.note = why(it)
            }
        return !talk.unserved
    }

    fun undo(root: String, id: String) {
        val talk = talk(root)
        talk.undoing[id] = true
        talk.refused.remove(id)
        scope.launch {
            attempt { link.undo(id) }
                .onSuccess { talk.turns = talk.turns.map { if (it.id == id) it.copy(undone = true) else it } }
                .onFailure { talk.refused[id] = why(it) }
            talk.undoing.remove(id)
        }
    }

    suspend fun gather(root: String): Boolean {
        attempt { link.sessions(root) }
            .onSuccess {
                mute.remove(root)
                notes.remove(root)
                sessions[root] = it
            }
            .onFailure {
                if (it is Refused && it.code == 404) mute[root] = true else notes[root] = why(it)
            }
        return mute[root] != true
    }

    suspend fun tail(id: String): Boolean {
        val tape = tape(id)
        val from = tape.next
        tape.gone = false
        attempt { link.session(id, from) }
            .onSuccess {
                if (tape.next != from) return@onSuccess
                if (it.next < from) {
                    tape.blocks.clear()
                    tape.next = 0
                    return@onSuccess
                }
                it.lines.forEach(tape::take)
                tape.next = it.next
                tape.read = true
                tape.note = ""
            }
            .onFailure {
                if (it is Refused && it.code == 404) tape.gone = true else tape.note = why(it)
            }
        return !tape.gone
    }

    fun tell(id: String) {
        val tape = tape(id)
        val text = tape.draft.trim()
        tape.draft = ""
        tape.sending = true
        scope.launch {
            attempt { link.tell(id, text) }
                .onSuccess { tape.note = "" }
                .onFailure {
                    if (tape.draft.isEmpty()) tape.draft = text
                    tape.note = why(it)
                }
            tape.sending = false
        }
    }
}
