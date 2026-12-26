package no.slytech.slyed

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.TaskAlt
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch

@Composable
fun Detail(desk: Desk, project: Project, id: String, back: () -> Unit) {
    val board = desk.boards[project.root]
    val task = board?.tasks?.firstOrNull { it.id == id }
    val asked = desk.questions[project.root].orEmpty().filter { it.task == id }
    val events = board?.events.orEmpty().distinct().filter { named(it.text, id) }.sortedByDescending { moment(it.at) }
    val scope = rememberCoroutineScope()

    suspend fun refresh() {
        desk.survey(project.root)
        desk.ask(project.root, 0)
    }

    Survey(desk, project.root)

    LaunchedEffect(project) { desk.ask(project.root, 3_000) }

    Screen(
        top = {
            Top(task?.title ?: "Task $id", "${project.name} · task $id", back) {
                Act(Icons.Rounded.Refresh, "Refresh") { scope.launch { refresh() } }
            }
        },
    ) {
        Pull(::refresh) {
            LazyColumn(Modifier.fillMaxSize().navigationBarsPadding(), contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                if (task == null) {
                    item("gone") { Empty(Icons.Rounded.TaskAlt, if (board == null) "Reading the board…" else "This task is no longer on the board", Modifier.fillParentMaxSize(), "Back to tasks", back) }
                    return@LazyColumn
                }
                item("facts") {
                    Pane {
                        if (task.title.length > 26) Text(task.title, color = Ink.fg, fontSize = 16.sp, lineHeight = 22.sp)
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            Text("State", color = Ink.dim, fontSize = 13.sp, modifier = Modifier.width(56.dp))
                            Lamp(tone(task.state))
                            Text(task.state.ifEmpty { "unknown" }, color = tone(task.state), fontSize = 14.sp)
                        }
                        Fact("Lane", task.lane.ifEmpty { "no lane" })
                        Fact("Agent", task.agent.ifEmpty { "nobody is on it" })
                    }
                }
                item("questions") { Head("Open questions", Modifier.padding(start = 4.dp, top = 8.dp)) }
                if (asked.isEmpty()) item("none") { Text("No open questions for this task", color = Ink.dim, fontSize = 14.sp, modifier = Modifier.padding(start = 4.dp)) }
                items(asked, key = { "question:${it.id}" }) { Asked(desk, project.root, it, Modifier.animateItem(), false) }
                feed(events, project.root, "Recent events") {}
            }
        }
    }
}

@Composable
private fun Fact(name: String, value: String) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Text(name, color = Ink.dim, fontSize = 13.sp, modifier = Modifier.width(56.dp))
        Text(value, color = Ink.fg, fontSize = 14.sp)
    }
}
