package no.slytech.slyed

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.rounded.Logout
import androidx.compose.material.icons.rounded.ArrowDropDown
import androidx.compose.material.icons.rounded.Folder
import androidx.compose.material.icons.rounded.FolderOff
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.WifiFind
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.AssistChip
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

@Composable
fun Home(desk: Desk, out: () -> Unit, open: (Project, String, String) -> Unit) {
    val scope = rememberCoroutineScope()
    val owner = LocalLifecycleOwner.current
    var leaving by rememberSaveable { mutableStateOf(false) }
    var draft by rememberSaveable { mutableStateOf("") }
    var picked by rememberSaveable { mutableStateOf("") }
    LaunchedEffect(desk, owner) {
        owner.repeatOnLifecycle(Lifecycle.State.STARTED) {
            while (true) {
                desk.look()
                delay(5_000)
            }
        }
    }
    val now = desk.machine
    val projects = now?.projects.orEmpty()
    val target = projects.firstOrNull { it.root == picked } ?: projects.firstOrNull()

    suspend fun refresh() {
        desk.look()
        desk.machine?.projects?.forEach { desk.ask(it.root, 2_000) }
    }

    if (target != null) Follow(desk, target.root)

    if (leaving) {
        AlertDialog(
            onDismissRequest = { leaving = false },
            title = { Text("Log out?", fontSize = 17.sp) },
            text = { Text("This phone forgets the Mac and needs a new code.", fontSize = 13.sp) },
            confirmButton = { TextButton(out) { Text("Log out") } },
            dismissButton = { TextButton({ leaving = false }) { Text("Cancel") } },
        )
    }

    Screen(
        top = {
            Top(now?.name ?: "Connecting…", now?.account.orEmpty()) {
                Way(desk.link)
                Act(Icons.Rounded.Refresh, "Refresh") { scope.launch { refresh() } }
                Act(Icons.AutoMirrored.Rounded.Logout, "Log out") { leaving = true }
            }
        },
        bottom = {
            if (target != null) {
                val talk = desk.talk(target.root)
                Composer(
                    draft = draft,
                    hint = "Ask Claude in ${target.name}",
                    change = { draft = it },
                    ready = draft.isNotBlank() && !talk.sending && talk.running.isEmpty(),
                    send = {
                        talk.drafts["new"] = draft
                        draft = ""
                        desk.send(target.root, "new")
                        open(target, "Claude", "chat:new")
                    },
                    modifier = Modifier.navigationBarsPadding(),
                    running = talk.running.isNotEmpty(),
                    stoppable = !talk.stopped,
                    stop = { desk.stop(target.root) },
                    offers = ideas,
                    tags = { Picker(projects, target) { picked = it.root } },
                )
            }
        },
    ) {
        Pull(::refresh) {
            LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                if (desk.fault.isNotEmpty()) item("fault") { Chip(desk.fault, Ink.bad, Modifier.animateItem()) }
                if (now == null) {
                    item("wait") { Empty(Icons.Rounded.WifiFind, "Looking for your Mac on this network and through ngrok", Modifier.fillParentMaxSize(), "Try again") { scope.launch { refresh() } } }
                    return@LazyColumn
                }
                item("machine") { Load(now) }
                item("projects") { Head("Projects", Modifier.padding(start = 4.dp, top = 4.dp)) }
                if (projects.isEmpty()) item("none") { Empty(Icons.Rounded.FolderOff, "No project is indexed on this machine", action = "Refresh") { scope.launch { refresh() } } }
                items(projects, key = { "project:${it.root}" }) { one ->
                    LaunchedEffect(desk, one.root, owner) {
                        owner.repeatOnLifecycle(Lifecycle.State.STARTED) {
                            while (true) {
                                desk.ask(one.root, 15_000)
                                delay(15_000)
                            }
                        }
                    }
                    Tile(Modifier.animateItem(), act = { open(one, "Tasks", "") }) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                            Icon(Icons.Rounded.Folder, null, Modifier.size(22.dp), tint = Ink.busy)
                            Column(Modifier.weight(1f)) {
                                Text(one.name, color = Ink.fg, fontSize = 14.sp, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text(brief(one.root), color = Ink.dim, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.StartEllipsis)
                            }
                            val count = desk.open(one.root)
                            if (count > 0) Count(count)
                            Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, Modifier.size(22.dp), tint = Ink.dim)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun Load(now: Machine) {
    Pane {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = if (now.meters.isEmpty()) Arrangement.SpaceEvenly else Arrangement.spacedBy(6.dp)) {
            Ring(now.cpu, "cpu", Ink.busy)
            Ring(now.memory, "memory", Ink.info)
            Ring(now.battery, if (now.plugged) "charging" else "battery", Ink.good)
            if (now.meters.isNotEmpty()) {
                Column(Modifier.weight(1f).padding(start = 6.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) { now.meters.forEach { Bar(it.id, it.share) } }
            }
        }
        if (now.level != "full") Chip(now.level, Ink.level(now.level))
        now.over.forEach { Text(it, color = Ink.bad, fontSize = 13.sp) }
    }
}

@Composable
private fun Picker(projects: List<Project>, target: Project, pick: (Project) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        AssistChip(
            onClick = { open = true },
            label = { Text(target.name, fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.widthIn(max = 140.dp)) },
            leadingIcon = { Icon(Icons.Rounded.Folder, null, Modifier.size(16.dp), tint = Ink.busy) },
            trailingIcon = { Icon(Icons.Rounded.ArrowDropDown, "Pick a project", Modifier.size(18.dp)) },
            shape = Ink.pill,
        )
        DropdownMenu(open, { open = false }) {
            projects.forEach { one ->
                DropdownMenuItem(
                    text = { Text(one.name, fontSize = 14.sp) },
                    onClick = {
                        pick(one)
                        open = false
                    },
                )
            }
        }
    }
}
