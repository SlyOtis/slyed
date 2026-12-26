package no.slytech.slyed

import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.CallSplit
import androidx.compose.material.icons.automirrored.rounded.Undo
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material.icons.rounded.ExpandLess
import androidx.compose.material.icons.rounded.ExpandMore
import androidx.compose.material.icons.rounded.HourglassEmpty
import androidx.compose.material.icons.rounded.MoreVert
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

private val dated = DateTimeFormatter.ofPattern("d MMM HH:mm", Locale.US).withZone(ZoneId.systemDefault())

fun stamp(at: String): String? = moment(at).takeIf { it != Instant.EPOCH }?.let(dated::format)

private fun short(count: Long): String = when {
    count >= 1_000_000 -> String.format(Locale.US, "%.1fM", count / 1_000_000.0)
    count >= 1_000 -> String.format(Locale.US, "%.1fk", count / 1_000.0)
    else -> "$count"
}

private fun opening(text: String): String = text.trim().split(Regex("\\s+")).take(4).joinToString(" ").take(32)

@Composable
fun Chat(desk: Desk, project: Project, id: String, back: () -> Unit) {
    val root = project.root
    val talk = desk.talk(root)
    val owner = LocalLifecycleOwner.current
    val list = rememberLazyListState()
    val scope = rememberCoroutineScope()
    val turns = threads(talk.turns).firstOrNull { thread -> thread.any { it.id == id } }.orEmpty()
    val key = turns.firstOrNull()?.id ?: id
    var forked by rememberSaveable(key) { mutableStateOf("") }
    val draft = talk.drafts[key].orEmpty()
    val here = turns.any { it.id == talk.running }
    val sending = talk.sending && talk.pending == key
    val last = turns.lastOrNull { it.session.isNotEmpty() }?.id.orEmpty()

    LaunchedEffect(desk, root, owner) {
        owner.repeatOnLifecycle(Lifecycle.State.STARTED) {
            while (desk.recall(root)) delay(5_000)
        }
    }

    LaunchedEffect(sending, talk.running) {
        if (sending || here) list.scrollToItem(0)
    }

    Screen(
        top = {
            Top(turns.firstOrNull()?.text?.trim()?.lineSequence()?.first() ?: "New chat", project.name, back) {
                Act(Icons.Rounded.Refresh, "Refresh") { scope.launch { desk.recall(root) } }
            }
        },
        bottom = {
            val busy = talk.running.isNotEmpty() && !here
            val told = talk.told.takeIf { it.isNotEmpty() && (here || (talk.pending == key && talk.tint == Ink.bad)) }
            Composer(
                draft = draft,
                hint = if (busy) "Claude is busy in another chat" else if (turns.isEmpty()) "Ask Claude in ${project.name}" else "Reply to Claude",
                change = { talk.drafts[key] = it },
                ready = draft.isNotBlank() && !talk.sending && talk.running.isEmpty(),
                send = { desk.send(root, key, forked.ifEmpty { last }, forked.isNotEmpty()) },
                modifier = Modifier.navigationBarsPadding(),
                running = here,
                stoppable = !talk.stopped,
                stop = { desk.stop(root) },
                offers = if (turns.isEmpty() && talk.running.isEmpty()) ideas else emptyList(),
                tags = if (forked.isEmpty() && told == null) null else {
                    {
                        if (forked.isNotEmpty()) Tag("forks ${opening(turns.firstOrNull { it.id == forked }?.text.orEmpty())}") { forked = "" }
                        if (told != null) Chip(told, talk.tint)
                    }
                },
            )
        },
    ) {
        if (talk.note.isNotEmpty()) Chip(talk.note, Ink.bad, Modifier.padding(horizontal = 16.dp, vertical = 8.dp))
        LazyColumn(Modifier.fillMaxSize(), state = list, reverseLayout = true, contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp, Alignment.Bottom)) {
            if (sending) {
                item("sending") {
                    Column(Modifier.animateItem(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Said(talk.asking)
                        LinearProgressIndicator(Modifier.fillMaxWidth().height(3.dp), color = Ink.busy, trackColor = Ink.line)
                    }
                }
            }
            items(turns.asReversed(), key = { "turn:${it.id}" }) {
                Told(desk, root, it, it.id == turns.last().id, forked == it.id, Modifier.animateItem()) { forked = if (forked == it.id) "" else it.id }
            }
            if (turns.isEmpty() && !sending) {
                item("empty") {
                    if (id == NEW) Empty(Icons.Rounded.AutoAwesome, "What should Claude do in ${project.name}?", Modifier.fillParentMaxSize())
                    else Empty(Icons.Rounded.HourglassEmpty, "Reading the conversation…", Modifier.fillParentMaxSize())
                }
            }
        }
    }
}

@Composable
private fun Said(text: String) {
    var whole by rememberSaveable { mutableStateOf(false) }
    Box(Modifier.fillMaxWidth().padding(start = 40.dp), contentAlignment = Alignment.CenterEnd) {
        Text(
            text.trim(),
            color = Ink.fg,
            fontSize = 14.sp,
            lineHeight = 20.sp,
            maxLines = if (whole) Int.MAX_VALUE else 8,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.glass(RoundedCornerShape(20.dp, 20.dp, 6.dp, 20.dp), Ink.chosen).clickable { whole = !whole }.padding(horizontal = 14.dp, vertical = 10.dp),
        )
    }
}

@Composable
private fun Told(desk: Desk, root: String, turn: Turn, latest: Boolean, forking: Boolean, modifier: Modifier, fork: () -> Unit) {
    val talk = desk.talk(root)
    val running = talk.running == turn.id
    val reply = talk.replies[turn.id]?.text.orEmpty()
    val all = remember(reply, root) { parts(reply, root) }
    var whole by rememberSaveable { mutableStateOf(false) }
    val long = !latest && !running && (all.size > 6 || reply.length > 600)

    LaunchedEffect(turn.id, turn.done, running) {
        if (turn.done && !running) desk.read(root, turn.id)
    }

    if (long && !whole) {
        Tile(modifier, act = { whole = true }) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(turn.text.trim(), color = Ink.fg, fontSize = 14.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Meta(talk, turn, false)
                }
                Icon(Icons.Rounded.ExpandMore, "Expand", Modifier.size(24.dp), tint = Ink.dim)
            }
        }
        return
    }

    Column(modifier.fillMaxWidth().animateContentSize(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Said(turn.text)
        Pane {
            if (all.isNotEmpty()) Prose(all, Modifier.fillMaxWidth())
            if (running) LinearProgressIndicator(Modifier.fillMaxWidth().height(3.dp), color = Ink.busy, trackColor = Ink.line)
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.weight(1f)) { Meta(talk, turn, running) }
                Acts(desk, root, turn, running, reply, forking, fork, if (long) ({ whole = false }) else null)
            }
            talk.refused[turn.id]?.let { Text(it, color = Ink.bad, fontSize = 13.sp) }
        }
    }
}

@Composable
private fun Meta(talk: Talk, turn: Turn, running: Boolean) {
    val spent = talk.spent[turn.id]
    val facts = listOfNotNull(
        "running".takeIf { running },
        "exit ${turn.code}".takeIf { turn.done && turn.code != 0 },
        "undone".takeIf { turn.undone },
        turn.cost.takeIf { it > 0 }?.let { String.format(Locale.US, "$%.2f", it) },
        spent?.takeIf { it.into > 0 || it.outof > 0 }?.let { "${short(it.into)} in · ${short(it.outof)} out" },
        turn.files.takeIf { it > 0 }?.let { if (it == 1) "1 file" else "$it files" },
        stamp(turn.at),
    )
    if (facts.isNotEmpty()) Text(facts.joinToString("  ·  "), color = if (turn.undone || (turn.done && turn.code != 0)) Ink.warn else Ink.dim, fontSize = 12.sp, lineHeight = 17.sp)
}

@Composable
private fun Acts(desk: Desk, root: String, turn: Turn, running: Boolean, reply: String, forking: Boolean, fork: () -> Unit, fold: (() -> Unit)?) {
    val talk = desk.talk(root)
    val context = LocalContext.current
    val haptic = LocalHapticFeedback.current
    var open by remember { mutableStateOf(false) }
    var armed by remember { mutableStateOf(false) }
    val live = !talk.unserved && turn.done && !running
    val branch = live && turn.session.isNotEmpty()
    val undo = live && turn.files > 0 && !turn.undone

    fun shut() {
        open = false
        armed = false
    }

    if (!branch && !undo && reply.isBlank() && fold == null) return
    Box {
        Act(Icons.Rounded.MoreVert, "Turn actions", tint = if (forking) Ink.busy else Ink.dim) { open = true }
        DropdownMenu(open, ::shut) {
            if (branch) {
                Item(Icons.AutoMirrored.Rounded.CallSplit, if (forking) "Do not fork" else "Fork from here") {
                    shut()
                    fork()
                }
            }
            if (reply.isNotBlank()) {
                Item(Icons.Rounded.ContentCopy, "Copy reply") {
                    shut()
                    copy(context, reply.trim())
                }
            }
            if (undo) {
                Item(Icons.AutoMirrored.Rounded.Undo, if (talk.undoing[turn.id] == true) "Undoing…" else if (armed) "Tap again to undo" else "Undo file changes", if (armed) Ink.bad else Ink.fg) {
                    haptic.performHapticFeedback(HapticFeedbackType.Confirm)
                    if (armed) {
                        desk.undo(root, turn.id)
                        shut()
                    } else {
                        armed = true
                    }
                }
            }
            if (fold != null) {
                Item(Icons.Rounded.ExpandLess, "Collapse") {
                    shut()
                    fold()
                }
            }
        }
    }
}

@Composable
private fun Item(icon: ImageVector, text: String, tint: Color = Ink.fg, act: () -> Unit) {
    DropdownMenuItem(text = { Text(text, color = tint) }, onClick = act, leadingIcon = { Icon(icon, null, Modifier.size(20.dp), tint = tint) })
}
