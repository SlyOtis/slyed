package no.slytech.slyed

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.ime
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AccountTree
import androidx.compose.material.icons.rounded.AddComment
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Memory
import androidx.compose.material.icons.rounded.MoreVert
import androidx.compose.material.icons.rounded.QuestionAnswer
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Repeat
import androidx.compose.material3.Badge
import androidx.compose.material3.BadgedBox
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.ShortNavigationBar
import androidx.compose.material3.ShortNavigationBarItem
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

private const val TASKS = "Tasks"
private const val CLAUDE = "Claude"
private const val QUESTIONS = "Questions"

private val doors = listOf(TASKS to Icons.Rounded.AccountTree, CLAUDE to Icons.Rounded.AutoAwesome, QUESTIONS to Icons.Rounded.QuestionAnswer)

private val tools: List<Pair<String, ImageVector>> = listOf("Loop" to Icons.Rounded.Repeat, "Memory" to Icons.Rounded.Memory)

@Composable
fun Work(desk: Desk, project: Project, first: String = TASKS, seat: String = "", back: () -> Unit) {
    var shown by rememberSaveable { mutableStateOf(first) }
    var open by rememberSaveable { mutableStateOf(seat) }
    val talk = desk.talk(project.root)
    val kept = rememberSaveableStateHolder()
    val owner = LocalLifecycleOwner.current
    val scope = rememberCoroutineScope()

    Follow(desk, project.root)

    LaunchedEffect(project, shown == QUESTIONS, owner) {
        val every = if (shown == QUESTIONS) 3_000L else 15_000L
        owner.repeatOnLifecycle(Lifecycle.State.STARTED) {
            while (true) {
                desk.ask(project.root, every)
                delay(every)
            }
        }
    }

    LaunchedEffect(talk.sent) {
        if (talk.sent.isEmpty()) return@LaunchedEffect
        if (open.startsWith("chat:")) open = "chat:${talk.sent}"
        talk.sent = ""
    }

    BackHandler { if (open.isEmpty()) back() else open = "" }

    suspend fun refresh() {
        when (shown) {
            TASKS -> desk.survey(project.root)
            QUESTIONS -> desk.ask(project.root, 0)
            else -> {
                desk.recall(project.root)
                desk.gather(project.root)
            }
        }
    }

    AnimatedContent(
        open,
        Modifier.fillMaxSize(),
        {
            val way = if (targetState.isEmpty()) -1 else 1
            (slideInHorizontally(tween(240)) { way * it / 8 } + fadeIn(tween(240))) togetherWith (slideOutHorizontally(tween(240)) { -way * it / 8 } + fadeOut(tween(120)))
        },
        contentKey = { it.substringBefore(':') },
        label = "level",
    ) { at ->
        if (at.isNotEmpty()) {
            val id = at.substringAfter(':')
            val close = { open = "" }
            kept.SaveableStateProvider(at) {
                when (at.substringBefore(':')) {
                    "task" -> Detail(desk, project, id, close)
                    "chat" -> Chat(desk, project, id, close)
                    "session" -> Script(desk, project, id, close)
                    else -> Page(desk, project, id, close)
                }
            }
        } else {
            Screen(
                top = {
                    Top(shown, project.name, back) {
                        Way(desk.link, quiet = true)
                        if (shown == CLAUDE) Act(Icons.Rounded.AddComment, "New chat") { open = "chat:$NEW" }
                        Act(Icons.Rounded.Refresh, "Refresh") { scope.launch { refresh() } }
                        Tools { open = "page:$it" }
                    }
                },
                bottom = {
                    if (WindowInsets.ime.getBottom(LocalDensity.current) == 0) {
                        ShortNavigationBar(Modifier.navigationBarsPadding().padding(start = 16.dp, end = 16.dp, bottom = 8.dp).glass(Ink.pill), containerColor = Color.Transparent, windowInsets = WindowInsets(0)) {
                            doors.forEach { (name, icon) ->
                                val count = if (name == QUESTIONS) desk.open(project.root) else 0
                                ShortNavigationBarItem(
                                    selected = shown == name,
                                    onClick = { shown = name },
                                    icon = {
                                        BadgedBox({ if (count > 0) Badge(containerColor = Ink.warn, contentColor = Ink.deep) { Text("$count") } }) {
                                            Icon(icon, null)
                                        }
                                    },
                                    label = { Text(name, fontSize = 12.sp, maxLines = 1) },
                                )
                            }
                        }
                    }
                },
            ) {
                AnimatedContent(shown, Modifier.fillMaxSize(), { fadeIn(tween(220, 60)) togetherWith fadeOut(tween(90)) }, label = "door") { door ->
                    kept.SaveableStateProvider(door) {
                        Column(Modifier.fillMaxSize()) {
                            when (door) {
                                TASKS -> Tasks(desk, project) { open = "task:$it" }
                                QUESTIONS -> Questions(desk, project.root)
                                else -> Claude(desk, project, { open = "chat:$it" }) { open = "session:$it" }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun Tools(pick: (String) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        Act(Icons.Rounded.MoreVert, "Project tools") { open = true }
        DropdownMenu(open, { open = false }) {
            tools.forEach { (name, icon) ->
                DropdownMenuItem(
                    text = { Text(name, fontSize = 15.sp) },
                    leadingIcon = { Icon(icon, null) },
                    onClick = {
                        open = false
                        pick(name)
                    },
                )
            }
        }
    }
}
