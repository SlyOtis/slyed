package no.slytech.slyed

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.CloudOff
import androidx.compose.material.icons.rounded.HourglassEmpty
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.delay
import java.util.Locale

const val NEW = "new"

fun threads(turns: List<Turn>): List<List<Turn>> = turns.groupBy { it.session.ifEmpty { it.id } }.values.map { it.reversed() }

@Composable
fun Claude(desk: Desk, project: Project, chat: (String) -> Unit, session: (String) -> Unit) {
    val root = project.root
    val talk = desk.talk(root)
    val owner = LocalLifecycleOwner.current
    val draft = talk.drafts[NEW].orEmpty()

    LaunchedEffect(desk, root, owner) {
        owner.repeatOnLifecycle(Lifecycle.State.STARTED) {
            while (desk.recall(root)) delay(5_000)
        }
    }

    LaunchedEffect(desk, root, owner) {
        owner.repeatOnLifecycle(Lifecycle.State.STARTED) {
            while (desk.gather(root)) delay(3_000)
        }
    }

    val own = threads(talk.turns)
    val live = if (desk.mute[root] == true) emptyList() else desk.sessions[root].orEmpty()
    val running = live.filter { one -> own.none { it.first().session == one.id } }

    Column(Modifier.fillMaxSize()) {
        Pull({ desk.recall(root); desk.gather(root) }, Modifier.weight(1f)) {
            LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                listOfNotNull(talk.note.ifEmpty { null }, desk.notes[root]).distinct().forEach { note ->
                    item("note:$note") { Chip(note, Ink.bad) }
                }
                if (running.isNotEmpty()) item("mac") { Head("Running on the Mac", Modifier.padding(start = 4.dp, top = 4.dp)) }
                items(running, key = { "session:${it.id}" }) { one -> Live(one, root, Modifier.animateItem()) { session(one.id) } }
                if (own.isNotEmpty()) item("phone") { Head("From this phone", Modifier.padding(start = 4.dp, top = 4.dp)) }
                items(own, key = { "thread:${it.first().id}" }) { turns ->
                    Thread(desk, root, turns, live.firstOrNull { it.id == turns.first().session }, Modifier.animateItem()) { chat(turns.first().id) }
                }
                if (own.isEmpty() && running.isEmpty()) {
                    item("empty") {
                        when {
                            talk.listed || talk.unserved -> Empty(Icons.Rounded.AutoAwesome, "No conversations in ${project.name} yet. Ask below to start one.", Modifier.fillParentMaxSize())
                            desk.link.away -> Empty(Icons.Rounded.CloudOff, "Waiting for the Mac")
                            else -> Empty(Icons.Rounded.HourglassEmpty, "Reading the conversations…")
                        }
                    }
                }
            }
        }
        Composer(
            draft = draft,
            hint = if (talk.running.isEmpty()) "Start a new chat" else "Claude is busy in another chat",
            change = { talk.drafts[NEW] = it },
            ready = draft.isNotBlank() && !talk.sending && talk.running.isEmpty(),
            send = {
                chat(NEW)
                desk.send(root, NEW)
            },
            offers = if (talk.running.isEmpty()) ideas else emptyList(),
        )
    }
}

@Composable
private fun Live(session: Session, root: String, modifier: Modifier, act: () -> Unit) {
    Tile(modifier, act = act) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Lamp(tone(session.state))
            Text(session.name, color = Ink.fg, fontSize = 14.sp, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
            Text(session.state, color = tone(session.state), fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
            if (session.questions.isNotEmpty()) Count(session.questions.size)
        }
        if (session.why.isNotEmpty()) Text(session.why, color = Ink.fg, fontSize = 12.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
        val last = session.last.trim()
        when {
            last.startsWith("· ") -> Tool(used(last, root))
            last.isNotEmpty() -> Text(styled(relative(last.lineSequence().first(), root)), color = Ink.dim, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

@Composable
private fun Thread(desk: Desk, root: String, turns: List<Turn>, session: Session?, modifier: Modifier, act: () -> Unit) {
    val talk = desk.talk(root)
    val last = turns.last()
    val running = turns.any { it.id == talk.running }
    val reply = talk.replies[last.id]?.text.orEmpty()
    val said = parts(reply, root).filterIsInstance<Part.Say>().lastOrNull()?.text.orEmpty()
    val cost = turns.sumOf { it.cost }

    LaunchedEffect(last.id, last.done) {
        if (last.done && !running) desk.read(root, last.id)
    }

    Tile(modifier, act = act) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            if (running || session != null) Lamp(if (running) Ink.busy else tone(session?.state.orEmpty()))
            Text(turns.first().text.trim(), color = Ink.fg, fontSize = 14.sp, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
            if (session != null && session.questions.isNotEmpty()) Count(session.questions.size)
        }
        if (said.isNotEmpty()) Text(styled(said.lineSequence().first()), color = Ink.dim, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        val facts = listOfNotNull(
            "running".takeIf { running },
            if (turns.size == 1) "1 turn" else "${turns.size} turns",
            cost.takeIf { it > 0 }?.let { String.format(Locale.US, "$%.2f", it) },
            stamp(last.at),
        )
        Text(facts.joinToString("  ·  "), color = if (running) Ink.busy else Ink.dim, fontSize = 12.sp, maxLines = 1)
    }
}
