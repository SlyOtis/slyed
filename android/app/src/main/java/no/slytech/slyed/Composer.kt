package no.slytech.slyed

import android.app.Activity
import android.content.Intent
import android.speech.RecognizerIntent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.Send
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material.icons.rounded.Stop
import androidx.compose.material3.FilledIconButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.InputChip
import androidx.compose.material3.SuggestionChip
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.delay

val ideas = listOf("What is running?", "Summarise the board", "Open questions").map { it to it }

@Composable
fun Idea(text: String, act: () -> Unit) {
    SuggestionChip(act, { Text(text, fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.widthIn(max = 240.dp)) }, shape = Ink.pill)
}

@Composable
fun Composer(
    draft: String,
    hint: String,
    change: (String) -> Unit,
    ready: Boolean,
    send: () -> Unit,
    modifier: Modifier = Modifier,
    running: Boolean = false,
    stoppable: Boolean = false,
    stop: () -> Unit = {},
    offers: List<Pair<String, String>> = emptyList(),
    tags: (@Composable () -> Unit)? = null,
) {
    val context = LocalContext.current
    val haptic = LocalHapticFeedback.current
    val typed by rememberUpdatedState(draft)
    val speech = remember { Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM) }
    val hears = remember { speech.resolveActivity(context.packageManager) != null }
    val listen = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
        if (result.resultCode != Activity.RESULT_OK) return@rememberLauncherForActivityResult
        val heard = result.data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull() ?: return@rememberLauncherForActivityResult
        change(if (typed.isBlank()) heard else "${typed.trimEnd()} $heard")
    }

    Column(modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 8.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        if (tags != null || (draft.isEmpty() && offers.isNotEmpty())) {
            Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                tags?.invoke()
                if (draft.isEmpty()) offers.forEach { (label, fill) -> Idea(label) { change(fill) } }
            }
        }
        Field(
            draft,
            hint,
            lines = 6,
            keys = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
            tail = {
                if (hears) {
                    Act(Icons.Rounded.Mic, "Dictate", Modifier.padding(vertical = 2.dp), tint = Ink.dim) {
                        runCatching { listen.launch(speech) }
                    }
                }
                val filled = IconButtonDefaults.filledIconButtonColors(containerColor = Ink.accent, contentColor = Ink.fg, disabledContainerColor = Ink.tile, disabledContentColor = Ink.dim)
                FilledIconButton(
                    onClick = {
                        haptic.performHapticFeedback(HapticFeedbackType.Confirm)
                        if (running) stop() else send()
                    },
                    enabled = if (running) stoppable else ready,
                    modifier = Modifier.padding(6.dp).size(40.dp),
                    colors = filled,
                ) {
                    Icon(if (running) Icons.Rounded.Stop else Icons.AutoMirrored.Rounded.Send, if (running) "Stop" else "Send", Modifier.size(20.dp))
                }
            },
            change = change,
        )
    }
}

@Composable
fun Tag(text: String, clear: () -> Unit) {
    InputChip(
        selected = true,
        onClick = clear,
        label = { Text(text, fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.widthIn(max = 220.dp)) },
        trailingIcon = { Icon(Icons.Rounded.Close, "Remove", Modifier.size(16.dp)) },
        shape = Ink.pill,
    )
}

@Composable
fun Follow(desk: Desk, root: String) {
    val talk = desk.talk(root)
    val owner = LocalLifecycleOwner.current
    LaunchedEffect(root, talk.running, owner) {
        if (talk.running.isEmpty()) return@LaunchedEffect
        owner.repeatOnLifecycle(Lifecycle.State.STARTED) {
            while (talk.running.isNotEmpty()) {
                desk.follow(root)
                delay(2_000)
            }
        }
    }
}
