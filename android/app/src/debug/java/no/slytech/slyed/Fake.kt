package no.slytech.slyed

import android.net.Uri
import org.json.JSONArray
import org.json.JSONObject
import java.time.OffsetDateTime

private fun json(vararg pairs: Pair<String, Any>): JSONObject = JSONObject().apply { pairs.forEach { put(it.first, it.second) } }

private fun list(vararg items: Any): JSONArray = JSONArray(items.toList())

class Fake(private val old: Boolean) {
    private class Run(val id: String, val text: String, val at: String, val session: String, var out: String, var done: Boolean, var code: Int, var cost: Double, var files: Int, var ticks: Int = 0, var undone: Boolean = false)

    private fun ago(minutes: Long): String = OffsetDateTime.now().minusMinutes(minutes).toString()

    private val runs = mutableListOf(
        Run("c3", "Add the meters under the load rings on the home screen", ago(1), "r-1", "Reading Home.kt and Glass.kt.\n", false, 0, 0.04, 0),
        Run("b2", "Fix the flicker when the board polls", ago(32), "r-1", "· Read /demo/slyed/app/src/main/java/no/slytech/slyed/Switchboard.kt\n· Bash grep -rn \"items(board\" /demo/slyed/app/src/main/java/no/slytech/slyed --include=*.kt | head -20\n· Edit /demo/slyed/app/src/main/java/no/slytech/slyed/Feed.kt\nThe list was **replaced on every poll**. The rows now have stable `key` values:\n\n```diff\n- items(latest) { one ->\n+ items(latest, key = { \"event:\${it.at}\" }) { one ->\n```\n\nChanged:\n- `Switchboard.kt`\n- `Feed.kt`\n- `Racks.kt`\n", true, 0, 0.12, 3),
        Run("a1", "Rename the project title in the header", ago(190), "r-0", "Done, one file changed.\n", true, 0, 0.03, 1),
    )

    private val talk = mutableMapOf(
        "s-1" to mutableListOf("I will start with the home screen.", "", "The meters go **under** the rings.", "· Read app/src/main/java/no/slytech/slyed/Home.kt", "· Edit app/src/main/java/no/slytech/slyed/Glass.kt", "Added `Bar`. Building now.", "· Bash slyed project on --root /demo/slyed/build/generated/stage/shop/with/a/very/long/folder/name/that/never/ends", "```kotlin\nfun bar(share: Int) {\n    val tint = if (share >= 90) Ink.bad else Ink.info // full\n    Text(\"\$share%\", color = tint)\n}\n```", "· Bash ./gradlew assembleDebug"),
        "s-2" to mutableListOf("The migration is ready, but it drops a column.", "Two answers are needed before it runs."),
        "s-3" to mutableListOf("All tests pass."),
    )

    @Synchronized
    fun answer(method: String, path: String, body: JSONObject?): Pair<Int, JSONObject> {
        val uri = Uri.parse(path)
        val from = uri.getQueryParameter("from")?.toIntOrNull() ?: 0
        val id = uri.getQueryParameter("id") ?: body?.optString("id").orEmpty()
        if (old && uri.path in listOf("/prompts", "/undo", "/sessions", "/session", "/tell")) return 404 to json("error" to "no such path")
        return when (uri.path) {
            "/state" -> 200 to state()
            "/board" -> 200 to board()
            "/cli" -> 200 to json("code" to 0, "out" to "\n    ${body?.optJSONArray("args")?.join(" ")}\n\n    ID  STATE   LANE     TITLE\n    7   doing   android  Meters on the home screen under the load rings, with the account line\n    8   review  macos    Sessions endpoint\n\n    2 tasks, root /demo/slyed/.claude\n")
            "/questions" -> 200 to json("questions" to list(json("id" to "7:Q1", "text" to "Ship the meters as bars or as rings?", "options" to list("bars", "rings"), "task" to "7")))
            "/answer", "/tell", "/stop" -> 200 to act(uri.path.orEmpty(), id, body)
            "/prompts" -> 200 to json("prompts" to JSONArray(runs.map { json("id" to it.id, "text" to it.text, "at" to it.at, "done" to it.done, "code" to it.code, "session" to it.session, "cost" to it.cost, "undone" to it.undone, "files" to it.files) }))
            "/prompt" -> if (method == "POST") 200 to ask(body) else prompted(id, from)
            "/undo" -> undo(id)
            "/sessions" -> 200 to sessions()
            "/session" -> talk[id]?.let { 200 to json("lines" to JSONArray(it.drop(from)), "next" to it.size) } ?: (404 to json("error" to "no such session"))
            else -> 404 to json("error" to "no such path")
        }
    }

    private fun state() = json(
        "name" to "Demo Mac",
        "cpu" to 37,
        "memory" to 64,
        "battery" to 81,
        "plugged" to true,
        "level" to "full",
        "projects" to list(json("root" to "/demo/slyed", "name" to "slyed")),
        "account" to if (old) "" else "demo@example.com",
        "meters" to if (old) list() else list(json("id" to "5h", "value" to "42"), json("id" to "7d", "value" to "73"), json("id" to "fable", "value" to "94")),
    )

    private fun board() = json(
        "tasks" to list(
            json("id" to "7", "title" to "Meters on the home screen", "state" to "doing", "lane" to "android", "agent" to "worker"),
            json("id" to "9", "title" to "Composer with dictation", "state" to "blocked", "lane" to "android", "agent" to ""),
            json("id" to "4", "title" to "Login by QR code", "state" to "done", "lane" to "android", "agent" to ""),
            json("id" to "5", "title" to "Glass theme", "state" to "done", "lane" to "android", "agent" to ""),
            json("id" to "6", "title" to "Board polling", "state" to "done", "lane" to "android", "agent" to ""),
            json("id" to "8", "title" to "Sessions endpoint", "state" to "review", "lane" to "macos", "agent" to "reviewer"),
        ),
        "events" to list(
            json("at" to ago(2), "text" to "worker started on task 7"),
            json("at" to ago(9), "text" to "reviewer started on task 8"),
            json("at" to ago(48), "text" to "worker ended on task 7: asked whether the meters are bars or rings"),
        ),
        "waits" to list("task 9 waits for task 7"),
    )

    private fun act(path: String, id: String, body: JSONObject?): JSONObject {
        if (path == "/tell") talk[id]?.addAll(listOf("· Told ${body?.optString("text")}", "Noted, carrying on."))
        if (path == "/stop") runs.firstOrNull { it.id == id }?.let {
            it.done = true
            it.code = 143
        }
        return json("ok" to true)
    }

    private fun ask(body: JSONObject?): JSONObject {
        val resume = body?.optString("resume").orEmpty()
        val session = runs.firstOrNull { it.id == resume }?.takeIf { body?.optBoolean("fork") != true }?.session ?: "r-${runs.size + 1}"
        val run = Run("d${runs.size + 1}", body?.optString("text").orEmpty(), ago(0), session, "Thinking about it.\n", false, 0, 0.01, 0)
        runs.add(0, run)
        return json("id" to run.id)
    }

    private fun prompted(id: String, from: Int): Pair<Int, JSONObject> {
        val run = runs.firstOrNull { it.id == id } ?: return 404 to json("error" to "no such prompt")
        if (!run.done) {
            run.ticks++
            run.out += "step ${run.ticks}: working through the files\n"
            run.cost += 0.01
            if (run.ticks >= 15) {
                run.done = true
                run.files = 2
                run.out += "\nDone.\n"
            }
        }
        val bytes = run.out.toByteArray()
        val out = String(bytes.drop(from).toByteArray())
        return 200 to json("out" to out, "next" to bytes.size, "done" to run.done, "code" to run.code, "session" to run.session, "cost" to run.cost, "tokens" to json("in" to 18_400 + run.ticks * 900, "out" to 2_100 + run.ticks * 120), "undone" to run.undone, "files" to run.files)
    }

    private fun undo(id: String): Pair<Int, JSONObject> {
        val run = runs.firstOrNull { it.id == id } ?: return 404 to json("error" to "no such prompt")
        if (id == "a1") return 409 to json("reason" to "a later turn changed the same file")
        run.undone = true
        return 200 to json("files" to run.files)
    }

    private fun sessions() = json(
        "sessions" to list(
            json("id" to "s-1", "name" to "slyed-android", "state" to "working", "why" to "building the app", "last" to "· Bash ./gradlew assembleDebug", "questions" to list()),
            json("id" to "s-2", "name" to "slyed-server", "state" to "blocked", "why" to "waits for two answers", "last" to "Two answers are needed before it runs.", "questions" to list(json("label" to "Q1", "text" to "Drop the old column in the same migration?"), json("label" to "Q2", "text" to "Run it now?"))),
            json("id" to "s-3", "name" to "slyed-docs", "state" to "idle", "why" to "", "last" to "All tests pass.", "questions" to list()),
        ),
    )
}
