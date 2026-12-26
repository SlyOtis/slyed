package no.slytech.slyed

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CloudOff
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material.icons.rounded.HourglassEmpty
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Terminal
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

private val nudges = listOf("What are you doing?", "Carry on", "Summarise").map { it to it }

@Composable
fun Script(desk: Desk, project: Project, id: String, back: () -> Unit) {
    val root = project.root
    val tape = desk.tape(id)
    val session = desk.sessions[root]?.firstOrNull { it.id == id }
    val owner = LocalLifecycleOwner.current
    val list = rememberLazyListState()
    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    LaunchedEffect(desk, id, owner) {
        owner.repeatOnLifecycle(Lifecycle.State.STARTED) {
            while (desk.tail(id)) delay(2_000)
        }
    }

    LaunchedEffect(desk, root, owner) {
        owner.repeatOnLifecycle(Lifecycle.State.STARTED) {
            while (desk.gather(root)) delay(3_000)
        }
    }

    Screen(
        top = {
            Top(session?.name ?: "Session", listOfNotNull(project.name, session?.state, session?.why?.ifEmpty { null }).joinToString(" · "), back) {
                Act(Icons.Rounded.ContentCopy, "Copy transcript", enabled = tape.blocks.isNotEmpty()) { copy(context, tape.blocks.joinToString("\n") { it.text }) }
                Act(Icons.Rounded.Refresh, "Refresh") { scope.launch { desk.tail(id) } }
            }
        },
        bottom = {
            val asked = session?.questions.orEmpty().map { one -> "${one.label} · ${one.text.take(40).trimEnd()}" to "${one.label}: " }
            if (tape.gone) Text("This session is no longer there", color = Ink.dim, fontSize = 13.sp, modifier = Modifier.padding(horizontal = 16.dp))
            if (tape.note.isNotEmpty()) Text(tape.note, color = Ink.bad, fontSize = 13.sp, modifier = Modifier.padding(horizontal = 16.dp))
            Composer(
                draft = tape.draft,
                hint = "Tell ${session?.name ?: "the session"}",
                change = { tape.draft = it },
                ready = tape.draft.isNotBlank() && !tape.sending && !tape.gone,
                send = { desk.tell(id) },
                modifier = Modifier.navigationBarsPadding(),
                offers = asked.ifEmpty { nudges },
            )
        },
    ) {
        LazyColumn(Modifier.fillMaxSize(), state = list, reverseLayout = true, contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp, Alignment.Bottom)) {
            items(tape.blocks.size, key = { tape.blocks.size - 1 - it }) {
                val block = tape.blocks[tape.blocks.size - 1 - it]
                if (block.tool) {
                    Prose(block.text, root, Modifier.padding(horizontal = 6.dp))
                } else if (block.text.isNotBlank()) {
                    Prose(block.text, root, Modifier.fillMaxWidth().glass().padding(14.dp))
                }
            }
            if (tape.blocks.isEmpty() && !tape.gone) {
                item("empty") {
                    val whole = Modifier.fillParentMaxSize()
                    when {
                        tape.read -> Empty(Icons.Rounded.Terminal, "Nothing said yet", whole)
                        desk.link.away -> Empty(Icons.Rounded.CloudOff, "Waiting for the Mac", whole)
                        else -> Empty(Icons.Rounded.HourglassEmpty, "Reading the session…", whole)
                    }
                }
            }
        }
    }
}
