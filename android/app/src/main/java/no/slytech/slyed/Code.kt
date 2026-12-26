package no.slytech.slyed

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

private val keywords = setOf(
    "abstract", "async", "await", "break", "case", "catch", "class", "const", "continue", "data", "def", "default", "defer", "do", "elif", "else", "enum", "esac",
    "export", "extension", "false", "fi", "final", "finally", "fn", "for", "from", "fun", "func", "function", "go", "guard", "if", "impl", "import", "in", "interface",
    "is", "let", "local", "match", "mut", "new", "nil", "none", "null", "object", "override", "package", "private", "protocol", "pub", "public", "return", "self", "static",
    "struct", "super", "suspend", "switch", "then", "this", "throw", "throws", "true", "try", "type", "typealias", "use", "val", "var", "when", "where", "while", "yield",
    "SELECT", "FROM", "WHERE", "INSERT", "INTO", "UPDATE", "DELETE", "CREATE", "ALTER", "DROP", "TABLE", "JOIN", "AND", "OR", "NOT", "NULL", "ORDER", "BY", "GROUP",
)

private val hashed = setOf("sh", "bash", "zsh", "shell", "python", "py", "yaml", "yml", "toml", "ruby", "rb", "dockerfile", "makefile", "just")

private val blue = Color(0xFF8CC4FF)

fun dedent(text: String): String {
    val lines = text.replace("\t", "    ").lines().dropWhile { it.isBlank() }.dropLastWhile { it.isBlank() }
    val common = lines.filter { it.isNotBlank() }.minOfOrNull { line -> line.length - line.trimStart().length } ?: 0
    return lines.joinToString("\n") { it.drop(common).trimEnd() }
}

fun paint(lang: String, body: String): AnnotatedString = buildAnnotatedString {
    append(body)
    val kind = lang.lowercase()
    if (kind == "diff" || kind == "patch") {
        var at = 0
        body.lines().forEach { line ->
            val tint = when {
                line.startsWith("+++") || line.startsWith("---") || line.startsWith("diff ") || line.startsWith("index ") -> Ink.dim
                line.startsWith("+") -> Ink.good
                line.startsWith("-") -> Ink.bad
                line.startsWith("@@") -> blue
                else -> null
            }
            if (tint != null) addStyle(SpanStyle(color = tint, background = tint.copy(alpha = 0.1f)), at, at + line.length)
            at += line.length + 1
        }
        return@buildAnnotatedString
    }
    val note = when {
        kind.isEmpty() || kind == "text" || kind == "table" -> "(?!)"
        kind in hashed -> "(?<![\\w$\\{])#[^\\n]*"
        kind == "sql" -> "--[^\\n]*"
        else -> "//[^\\n]*|/\\*[\\s\\S]*?\\*/"
    }
    val quoted = if (kind.isEmpty() || kind == "text") "\"(?:\\\\.|[^\"\\\\\\n])*\"" else "\"(?:\\\\.|[^\"\\\\\\n])*\"|'(?:\\\\.|[^'\\\\\\n])*'|`[^`\\n]*`"
    Regex("($quoted)|($note)|(\\b\\d[\\d_.]*\\b)|(\\b[A-Za-z_]\\w*\\b)").findAll(body).forEach { found ->
        val style = when {
            found.groups[1] != null -> SpanStyle(color = Ink.good)
            found.groups[2] != null -> SpanStyle(color = Ink.dim, fontStyle = FontStyle.Italic)
            found.groups[3] != null -> SpanStyle(color = Ink.warn)
            kind.isNotEmpty() && kind != "text" && found.value in keywords -> SpanStyle(color = Ink.busy)
            else -> null
        }
        if (style != null) addStyle(style, found.range.first, found.range.last + 1)
    }
}

fun copy(context: Context, text: String) {
    context.getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newPlainText("Slyed", text))
}

@Composable
fun Code(lang: String, body: String, modifier: Modifier = Modifier, fill: Boolean = false, tag: @Composable () -> Unit = {}) {
    val context = LocalContext.current
    val painted = remember(lang, body) { paint(lang, body) }
    Column(modifier.fillMaxWidth().glass(Ink.row, Ink.well)) {
        Row(Modifier.fillMaxWidth().height(40.dp).background(Ink.tile).padding(start = 12.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(lang.ifEmpty { "text" }, color = Ink.dim, fontSize = 12.sp, fontFamily = FontFamily.Monospace)
            tag()
            Row(Modifier.weight(1f), horizontalArrangement = Arrangement.End) {
                Act(Icons.Rounded.ContentCopy, "Copy code", tint = Ink.dim) { copy(context, body) }
            }
        }
        val scroll = if (fill) Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()) else Modifier
        SelectionContainer(scroll.fillMaxWidth()) {
            Text(painted, color = Ink.fg, fontSize = 12.sp, lineHeight = 18.sp, fontFamily = FontFamily.Monospace, softWrap = false, modifier = Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 12.dp, vertical = 10.dp))
        }
    }
}
