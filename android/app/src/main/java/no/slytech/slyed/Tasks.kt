package no.slytech.slyed

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AccountTree
import androidx.compose.material.icons.rounded.CloudOff
import androidx.compose.material.icons.rounded.HourglassEmpty
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

fun named(text: String, id: String): Boolean = id.isNotEmpty() && Regex("\\btask ${Regex.escape(id)}(?![\\w-])").containsMatchIn(text)

@Composable
fun Survey(desk: Desk, root: String) {
    val owner = LocalLifecycleOwner.current
    LaunchedEffect(desk, root, owner) {
        owner.repeatOnLifecycle(Lifecycle.State.STARTED) {
            while (true) {
                desk.survey(root)
                delay(3_000)
            }
        }
    }
}

@Composable
fun Tasks(desk: Desk, project: Project, pick: (String) -> Unit) {
    val board = desk.boards[project.root]
    val note = desk.faults[project.root].orEmpty()
    val balls = remember { mutableStateListOf<Ball>() }
    val seen = remember { mutableSetOf<Happening>() }
    val primed = remember { booleanArrayOf(false) }
    val latest = remember(board?.events) { board?.events.orEmpty().distinct().sortedByDescending { moment(it.at) }.take(40) }
    val scope = rememberCoroutineScope()
    val again = { scope.launch { desk.survey(project.root) }; Unit }

    fun fire(events: List<Happening>) {
        val tasks = board?.tasks ?: return
        events.flatMap { event -> tasks.map { it.id }.filter { named(event.text, it) } }.take(12).forEachIndexed { at, id -> balls.add(Ball(id, at)) }
    }

    Survey(desk, project.root)

    LaunchedEffect(board) {
        if (board == null) return@LaunchedEffect
        val fresh = board.events.filter { seen.add(it) }
        if (primed[0]) fire(fresh.sortedBy { moment(it.at) })
        primed[0] = true
    }

    Pull({ desk.survey(project.root) }) {
        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (note.isNotEmpty()) item("note") { Chip(note, Ink.bad, Modifier.animateItem()) }
            if (board == null || (board.tasks.isEmpty() && latest.isEmpty())) {
                item("empty") {
                    val whole = Modifier.fillParentMaxSize()
                    when {
                        board != null -> Empty(Icons.Rounded.AccountTree, "No tasks here: tasks are off for this project", whole, "Check again", again)
                        desk.link.away -> Empty(Icons.Rounded.CloudOff, "Waiting for the Mac", whole, "Try again", again)
                        note.isEmpty() -> Empty(Icons.Rounded.HourglassEmpty, "Reading the board…", whole)
                    }
                }
                return@LazyColumn
            }
            items(board.waits, key = { "wait:$it" }) {
                Tile(Modifier.animateItem(), Ink.warn.copy(alpha = 0.12f)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        Chip("waits", Ink.warn)
                        Text(styled(relative(it, project.root).trim()), color = Ink.fg, fontSize = 14.sp)
                    }
                }
            }
            if (board.tasks.isNotEmpty()) item("rail") { Racks(board.tasks, balls, pick) }
            feed(latest, project.root) { fire(listOf(it)) }
        }
    }
}
