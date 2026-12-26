package no.slytech.slyed

import android.net.Uri
import android.os.SystemClock
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URI
import java.net.URL
import kotlin.math.roundToInt

class Refused(val code: Int, message: String) : Exception(message)

private class Gone(val sent: Boolean) : IOException()

data class Project(val root: String, val name: String)

data class Tunnel(val local: String, val url: String)

data class Machine(
    val name: String,
    val cpu: Int,
    val memory: Int,
    val battery: Int,
    val plugged: Boolean,
    val level: String,
    val over: List<String>,
    val projects: List<Project>,
    val tunnel: Tunnel?,
    val account: String,
    val meters: List<Meter>,
)

data class Meter(val id: String, val share: Int)

data class Ran(val code: Int, val out: String)

data class Prompted(
    val out: String,
    val next: Int,
    val done: Boolean,
    val code: Int,
    val session: String,
    val cost: Double,
    val into: Long,
    val outof: Long,
    val undone: Boolean,
    val files: Int,
)

data class Turn(
    val id: String,
    val text: String,
    val at: String,
    val done: Boolean,
    val code: Int,
    val session: String,
    val cost: Double,
    val undone: Boolean,
    val files: Int,
)

data class Ask(val label: String, val text: String)

data class Session(val id: String, val name: String, val state: String, val why: String, val last: String, val questions: List<Ask>)

data class Lines(val lines: List<String>, val next: Int)

data class Mod(val id: String, val title: String, val state: String, val lane: String, val agent: String)

data class Happening(val at: String, val text: String)

data class Board(val tasks: List<Mod>, val events: List<Happening>, val waits: List<String>)

data class Question(val id: String, val text: String, val options: List<String>, val task: String)

private const val WAIT = "too many refused requests, wait a minute"

private fun JSONObject.text(key: String): String = if (isNull(key)) "" else optString(key)

private fun JSONObject.strings(key: String): List<String> = optJSONArray(key)?.let { list -> List(list.length()) { list.optString(it) }.filter { it.isNotBlank() } } ?: emptyList()

private fun JSONObject.objects(key: String): List<JSONObject> = optJSONArray(key)?.let { list -> List(list.length()) { list.optJSONObject(it) }.filterNotNull() } ?: emptyList()

private fun near(host: String): Boolean {
    if (host.endsWith(".local")) return true
    val parts = host.split(".")
    if (parts.size != 4 || parts.any { it.isEmpty() || it.any { c -> c !in '0'..'9' } || (it.length > 1 && it[0] == '0') || it.length > 3 || it.toInt() > 255 }) return false
    val (first, second) = parts.map { it.toInt() }
    return first == 10 || (first == 172 && second in 16..31) || (first == 192 && second == 168) || (first == 169 && second == 254)
}

fun allowed(address: String): Boolean {
    val read = runCatching { URI(address) }.getOrNull() ?: return false
    val host = read.host?.lowercase() ?: return false
    if (read.userInfo != null) return false
    return when (read.scheme) {
        "https" -> true
        "http" -> near(host)
        else -> false
    }
}

fun plain(address: String): Boolean = address.startsWith("http://") && allowed(address)

fun sealed(address: String): Boolean = address.startsWith("https://") && allowed(address)

class Link(local: String, remote: String, private val token: String = "", private val wire: ((method: String, path: String, body: JSONObject?) -> Pair<Int, JSONObject>)? = null, private val kept: (local: String, remote: String) -> Unit = { _, _ -> }) {
    var local = local
        private set
    var remote = remote
        private set
    var using by mutableStateOf("")
        private set
    var away by mutableStateOf(false)
        private set
    var held by mutableStateOf(false)
        private set
    private var spare = ""
    private var probed = 0L
    private var until = 0L
    private var misses = 0

    fun learn(tunnel: Tunnel) {
        val before = local to remote
        spare = tunnel.local.trimEnd('/').takeIf { plain(it) } ?: ""
        if (local.isEmpty()) local = spare
        remote = tunnel.url.trimEnd('/').takeIf { sealed(it) } ?: ""
        if (before != local to remote) kept(local, remote)
    }

    private fun routes(): List<Pair<String, String>> {
        val close = listOf(local, spare).filter { plain(it) }.distinct().map { "local" to it }
        val far = listOf(remote).filter { sealed(it) }.map { "remote" to it }
        return if (using == "remote" && SystemClock.elapsedRealtime() - probed < 20_000) far + close else close + far
    }

    private fun hit(base: String, method: String, path: String, body: JSONObject?, connect: Int, patience: Int): Pair<Int, JSONObject> {
        var sent = false
        var open: HttpURLConnection? = null
        try {
            val one = URL(base.trimEnd('/') + path).openConnection() as HttpURLConnection
            open = one
            one.requestMethod = method
            one.instanceFollowRedirects = false
            one.connectTimeout = connect
            one.readTimeout = patience
            one.setRequestProperty("ngrok-skip-browser-warning", "1")
            one.setRequestProperty("Accept", "application/json")
            if (token.isNotEmpty()) one.setRequestProperty("Authorization", "Bearer $token")
            val bytes = body?.toString()?.toByteArray()
            if (bytes != null) {
                one.doOutput = true
                one.setFixedLengthStreamingMode(bytes.size)
                one.setRequestProperty("Content-Type", "application/json")
            }
            one.connect()
            sent = true
            if (bytes != null) one.outputStream.use { it.write(bytes) }
            val code = one.responseCode
            if (one.getHeaderField("ngrok-error-code") != null || code in 502..504) throw Gone(false)
            val text = (if (code < 400) one.inputStream else one.errorStream)?.bufferedReader()?.use { it.readText() } ?: ""
            val read = runCatching { JSONObject(text) }.getOrNull()
            if (read == null && code < 300) throw Gone(true)
            return code to (read ?: JSONObject())
        } catch (gone: Gone) {
            throw gone
        } catch (broken: IOException) {
            throw Gone(sent)
        } finally {
            open?.disconnect()
        }
    }

    private fun missed() {
        misses++
        if (misses >= 2) away = true
    }

    private suspend fun call(method: String, path: String, body: JSONObject? = null, patience: Int = 20_000): JSONObject {
        if (SystemClock.elapsedRealtime() < until) throw Refused(429, WAIT)
        for ((way, base) in routes()) {
            val close = way == "local"
            if (close) probed = SystemClock.elapsedRealtime()
            val connect = if (!close) 8_000 else if (remote.isEmpty()) 5_000 else 1_500
            val (code, read) = try {
                withContext(Dispatchers.IO) { wire?.invoke(method, path, body) ?: hit(base, method, path, body, connect, patience) }
            } catch (gone: Gone) {
                if (gone.sent && method != "GET") {
                    missed()
                    throw gone
                }
                continue
            }
            misses = 0
            away = false
            using = way
            if (close && base != local) {
                local = base
                kept(local, remote)
            }
            held = code == 429
            if (held) {
                until = SystemClock.elapsedRealtime() + 60_000
                throw Refused(code, WAIT)
            }
            if (code >= 300) throw Refused(code, read.text("error").ifEmpty { read.text("reason") }.ifEmpty { "the machine answered $code" })
            return read
        }
        missed()
        throw IOException("the machine does not answer")
    }

    suspend fun login(code: String, name: String): String =
        call("POST", "/login", JSONObject().put("code", code.trim()).put("name", name)).getString("token")

    suspend fun state(): Machine {
        val read = call("GET", "/state")
        return Machine(
            name = read.text("name"),
            cpu = read.optInt("cpu"),
            memory = read.optInt("memory"),
            battery = read.optInt("battery", -1),
            plugged = read.optBoolean("plugged"),
            level = read.text("level"),
            over = read.strings("over"),
            projects = read.objects("projects").map { Project(it.text("root"), it.text("name")) }.distinctBy { it.root },
            tunnel = read.optJSONObject("tunnel")?.let { Tunnel(it.text("local"), it.text("url")) },
            account = read.text("account"),
            meters = read.objects("meters").mapNotNull { one -> one.text("value").toDoubleOrNull()?.let { Meter(one.text("id"), it.roundToInt()) } },
        )
    }

    suspend fun cli(root: String, args: List<String>): Ran {
        val read = call("POST", "/cli", JSONObject().put("root", root).put("args", JSONArray(args)), 120_000)
        return Ran(read.optInt("code"), read.optString("out"))
    }

    suspend fun prompt(root: String, text: String, resume: String, fork: Boolean): String {
        val body = JSONObject().put("root", root).put("text", text)
        if (resume.isNotEmpty()) body.put("resume", resume)
        if (resume.isNotEmpty() && fork) body.put("fork", true)
        return call("POST", "/prompt", body).getString("id")
    }

    suspend fun prompted(id: String, from: Int): Prompted {
        val read = call("GET", "/prompt?id=${Uri.encode(id)}&from=$from")
        val out = read.text("out")
        val tokens = read.optJSONObject("tokens")
        return Prompted(
            out = out,
            next = read.optInt("next", from + out.toByteArray().size),
            done = read.optBoolean("done"),
            code = read.optInt("code"),
            session = read.text("session"),
            cost = read.optDouble("cost", 0.0),
            into = tokens?.optLong("in") ?: -1,
            outof = tokens?.optLong("out") ?: -1,
            undone = read.optBoolean("undone"),
            files = read.optInt("files", -1),
        )
    }

    suspend fun prompts(root: String): List<Turn> =
        call("GET", "/prompts?root=${Uri.encode(root)}").objects("prompts")
            .map { Turn(it.text("id"), it.text("text"), it.text("at"), it.optBoolean("done"), it.optInt("code"), it.text("session"), it.optDouble("cost", 0.0), it.optBoolean("undone"), it.optInt("files")) }
            .distinctBy { it.id }

    suspend fun undo(id: String): Int = call("POST", "/undo", JSONObject().put("id", id), 60_000).optInt("files")

    suspend fun sessions(root: String): List<Session> =
        call("GET", "/sessions?root=${Uri.encode(root)}").objects("sessions")
            .map { one -> Session(one.text("id"), one.text("name"), one.text("state"), one.text("why"), one.text("last"), one.objects("questions").map { Ask(it.text("label"), it.text("text")) }.distinctBy { it.label }) }
            .distinctBy { it.id }

    suspend fun session(id: String, from: Int): Lines {
        val read = call("GET", "/session?id=${Uri.encode(id)}&from=$from")
        val lines = read.optJSONArray("lines")?.let { list -> List(list.length()) { list.optString(it) } } ?: emptyList()
        return Lines(lines, read.optInt("next", from + lines.size))
    }

    suspend fun tell(id: String, text: String) {
        call("POST", "/tell", JSONObject().put("id", id).put("text", text))
    }

    suspend fun stop(id: String) {
        call("POST", "/stop", JSONObject().put("id", id))
    }

    suspend fun questions(root: String): List<Question> =
        call("GET", "/questions?root=${Uri.encode(root)}").objects("questions")
            .map { Question(it.text("id"), it.text("text"), it.strings("options").distinct(), it.text("task")) }
            .distinctBy { it.id }

    suspend fun answer(root: String, id: String, text: String) {
        call("POST", "/answer", JSONObject().put("root", root).put("id", id).put("text", text))
    }

    suspend fun board(root: String): Board {
        val read = call("GET", "/board?root=${Uri.encode(root)}")
        return Board(
            tasks = read.objects("tasks").map { Mod(it.text("id"), it.text("title"), it.text("state"), it.text("lane"), it.text("agent")) },
            events = read.objects("events").map { Happening(it.text("at"), it.text("text")) },
            waits = read.strings("waits").distinct(),
        )
    }
}
