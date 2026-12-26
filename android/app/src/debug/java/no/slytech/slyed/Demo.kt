package no.slytech.slyed

import android.graphics.Color
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue

class Demo : ComponentActivity() {
    override fun onCreate(saved: Bundle?) {
        super.onCreate(saved)
        enableEdgeToEdge(SystemBarStyle.dark(Color.TRANSPARENT), SystemBarStyle.dark(Color.TRANSPARENT))
        val url = intent.getStringExtra("url")
        val link = if (url != null) Link(url, "", "demo") else Link("http://192.168.0.2:8765", "", "demo", Fake(intent.getBooleanExtra("old", false))::answer)
        val desk = Desk(link) {}
        val slyed = Project("/demo/slyed", "slyed")
        val named = intent.getStringExtra("view") ?: "Tasks"
        val view = if (named == "Loop" || named == "Memory") "Tasks" else named
        val seat = listOf("task", "chat", "session").firstNotNullOfOrNull { kind -> intent.getStringExtra(kind)?.let { "$kind:$it" } } ?: if (view != named) "page:$named" else ""
        val home = intent.getStringExtra("screen") == "home"
        setContent {
            var project by rememberSaveable(stateSaver = Seat) { mutableStateOf<Project?>(if (home) null else slyed) }
            var first by rememberSaveable { mutableStateOf(view) }
            var opened by rememberSaveable { mutableStateOf(seat) }
            Backdrop {
                val open = project
                if (intent.getStringExtra("screen") == "login") {
                    Login("") { _, _, _ -> finish() }
                } else if (open == null) {
                    Home(desk, { finish() }) { picked, at, inside ->
                        first = at
                        opened = inside
                        project = picked
                    }
                } else {
                    Work(desk, open, first, opened) { if (home) project = null else finish() }
                }
            }
        }
    }
}
