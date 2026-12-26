package no.slytech.slyed

import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.Send
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.CloudOff
import androidx.compose.material.icons.rounded.HourglassEmpty
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch

@Composable
fun Questions(desk: Desk, root: String) {
    val list = desk.questions[root]
    val scope = rememberCoroutineScope()
    val again = { scope.launch { desk.ask(root, 0) }; Unit }
    Pull({ desk.ask(root, 0) }) {
        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            val unserved = desk.unserved[root] == true
            if (unserved || list.isNullOrEmpty()) {
                item("note") {
                    val whole = Modifier.fillParentMaxSize()
                    when {
                        unserved -> Empty(Icons.Rounded.CloudOff, "This Mac does not serve questions yet", whole, "Try again", again)
                        list != null -> Empty(Icons.Rounded.CheckCircle, "No open questions. Claude has what it needs.", whole, "Check again", again)
                        desk.link.away -> Empty(Icons.Rounded.CloudOff, "Waiting for the Mac", whole, "Try again", again)
                        else -> Empty(Icons.Rounded.HourglassEmpty, "Reading the questions…", whole)
                    }
                }
            }
            items(list.orEmpty(), key = { "question:${it.id}" }) { Asked(desk, root, it, Modifier.animateItem()) }
        }
    }
}

@Composable
fun Asked(desk: Desk, root: String, question: Question, modifier: Modifier, tagged: Boolean = true) {
    var draft by rememberSaveable { mutableStateOf("") }
    var said by remember { mutableStateOf("") }
    val haptic = LocalHapticFeedback.current

    fun reply(text: String) {
        haptic.performHapticFeedback(HapticFeedbackType.Confirm)
        said = ""
        desk.answer(root, question.id, text) { said = it }
    }

    Pane(modifier.animateContentSize()) {
        if (tagged && question.task.isNotEmpty()) Row { Chip("task ${question.task}", Ink.warn) }
        Prose(question.text, root, Modifier.fillMaxWidth())
        if (desk.waiting(root, question.id)) {
            Text("sent, waiting for the Mac", color = Ink.busy, fontSize = 13.sp)
        } else {
            if (question.options.isNotEmpty()) {
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(0.dp)) {
                    question.options.forEach { option -> Idea(option) { reply(option) } }
                }
            }
            Field(
                draft,
                "Or answer in your words",
                lines = 4,
                keys = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
                tail = { Act(Icons.AutoMirrored.Rounded.Send, "Answer", tint = Ink.busy, enabled = draft.isNotBlank()) { reply(draft.trim()) } },
            ) { draft = it }
            if (said.isNotEmpty()) Text(said, color = Ink.bad, fontSize = 13.sp)
        }
    }
}
