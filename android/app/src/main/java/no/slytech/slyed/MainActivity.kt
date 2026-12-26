package no.slytech.slyed

import android.graphics.Color
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue

private const val HOME = "home"

val Seat = listSaver<Project?, String>(
    save = { if (it == null) emptyList() else listOf(it.root, it.name) },
    restore = { Project(it[0], it[1]) },
)

class MainActivity : ComponentActivity() {
    private var desk by mutableStateOf<Desk?>(null)

    override fun onCreate(saved: Bundle?) {
        super.onCreate(saved)
        enableEdgeToEdge(SystemBarStyle.dark(Color.TRANSPARENT), SystemBarStyle.dark(Color.TRANSPARENT))
        val keep = Keep(this)
        if (keep.token.isNotEmpty()) enter(keep)
        setContent {
            val kept = rememberSaveableStateHolder()
            var project by rememberSaveable(stateSaver = Seat) { mutableStateOf<Project?>(null) }
            var first by rememberSaveable { mutableStateOf("Tasks") }
            var seat by rememberSaveable { mutableStateOf("") }
            Backdrop {
                val live = desk
                val open = project
                when {
                    live == null -> {
                        SideEffect { project = null }
                        Login(keep.local.ifEmpty { keep.remote }) { local, remote, token ->
                            keep.local = local
                            keep.remote = remote
                            keep.token = token
                            enter(keep)
                        }
                    }
                    open == null -> kept.SaveableStateProvider(HOME) {
                        Home(live, { out(keep) }) { picked, view, at ->
                            first = view
                            seat = at
                            project = picked
                        }
                    }
                    else -> Work(live, open, first, seat) { project = null }
                }
            }
        }
    }

    private fun enter(keep: Keep) {
        val link = Link(keep.local, keep.remote, keep.token) { local, remote ->
            keep.local = local
            keep.remote = remote
        }
        desk = Desk(link) { out(keep) }
    }

    private fun out(keep: Keep) {
        keep.token = ""
        desk?.close()
        desk = null
    }

    override fun onDestroy() {
        desk?.close()
        super.onDestroy()
    }
}
