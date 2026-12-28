package no.slytech.slyed

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch

@Composable
fun Page(desk: Desk, project: Project, name: String, back: () -> Unit) {
    val scope = rememberCoroutineScope()
    val page = desk.pages["${project.root}\n$name"]
    val body = dedent(relative(page?.text.orEmpty(), project.root))

    suspend fun refresh() {
        desk.show(project.root, name, if (name == "Loop") listOf("loop", "status", "--here") else listOf(name.lowercase())).join()
    }

    LaunchedEffect(project, name) { refresh() }

    Screen(
        top = {
            Top(name, project.name, back) {
                Act(Icons.Rounded.Refresh, "Refresh") { scope.launch { refresh() } }
            }
        },
    ) {
        Pull(::refresh) {
            Column(Modifier.fillMaxSize().navigationBarsPadding().padding(16.dp)) {
                Code("", body.ifEmpty { "Nothing to show" }, Modifier.weight(1f, fill = false), fill = true) {
                    page?.let { Chip(it.state, it.tint) }
                }
            }
        }
    }
}
