package no.slytech.slyed

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.Send
import androidx.compose.material.icons.rounded.Build
import androidx.compose.material.icons.rounded.Description
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.Language
import androidx.compose.material.icons.automirrored.rounded.NoteAdd
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.SmartToy
import androidx.compose.material.icons.rounded.Terminal
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

sealed interface Part {
    data class Use(val tool: String, val arg: String) : Part
    data class Fence(val lang: String, val body: String) : Part
    data class Say(val text: String, val mark: String = "", val depth: Int = 0, val head: Boolean = false) : Part
}

private val bullet = Regex("^(\\s*)(?:[-*+]|(\\d{1,3}[.)]))\\s+(.*)$")
private val heading = Regex("^\\s{0,3}#{1,6}\\s+(.*)$")
private val inline = Regex("`([^`\\n]+)`|\\*\\*([^*\\n]+)\\*\\*|\\[([^\\]\\n]+)\\]\\(([^)\\s]+)\\)")

fun relative(text: String, root: String): String {
    if (root.length < 2) return text
    val bare = root.trimEnd('/').removePrefix("/private")
    return text.replace(Regex("(?:/private)?${Regex.escape(bare)}(/|(?![\\w.-]))")) { if (it.groupValues[1] == "/") "" else "." }
}

fun used(line: String, root: String): Part.Use {
    val rest = line.trim().removePrefix("·").trim()
    return Part.Use(rest.substringBefore(' '), relative(rest.substringAfter(' ', ""), root).trim())
}

fun parts(text: String, root: String): List<Part> {
    val found = mutableListOf<Part>()
    val held = mutableListOf<String>()
    fun flush() {
        if (held.isNotEmpty()) found.add(Part.Say(held.joinToString("\n")))
        held.clear()
    }
    val lines = text.lines()
    var at = 0
    while (at < lines.size) {
        val line = lines[at]
        val bare = line.trim()
        val item = bullet.matchEntire(line)
        val title = heading.matchEntire(line)
        when {
            bare.startsWith("```") -> {
                flush()
                val body = mutableListOf<String>()
                at++
                while (at < lines.size && !lines[at].trim().startsWith("```")) body.add(lines[at++])
                found.add(Part.Fence(bare.trimStart('`').trim().substringBefore(' '), dedent(body.joinToString("\n"))))
            }
            line.startsWith("· ") -> {
                flush()
                found.add(used(line, root))
            }
            line.startsWith("diff --git ") || line.startsWith("@@ ") -> {
                flush()
                val body = mutableListOf(line)
                while (at + 1 < lines.size && lines[at + 1].let { it.isNotEmpty() && (it[0] in " +-@\\" || it.startsWith("diff ") || it.startsWith("index ")) }) body.add(lines[++at])
                found.add(Part.Fence("diff", body.joinToString("\n")))
            }
            bare.startsWith("|") -> {
                flush()
                val body = mutableListOf(bare)
                while (at + 1 < lines.size && lines[at + 1].trim().startsWith("|")) body.add(lines[++at].trim())
                found.add(Part.Fence("table", body.joinToString("\n")))
            }
            bare.isEmpty() -> flush()
            title != null -> {
                flush()
                found.add(Part.Say(title.groupValues[1], head = true))
            }
            item != null -> {
                flush()
                found.add(Part.Say(item.groupValues[3], item.groupValues[2].ifEmpty { "•" }, (item.groupValues[1].length / 2).coerceAtMost(3)))
            }
            else -> held.add(bare)
        }
        at++
    }
    flush()
    return found
}

fun styled(text: String): AnnotatedString = buildAnnotatedString {
    var from = 0
    inline.findAll(text).forEach { found ->
        append(text.substring(from, found.range.first))
        val (code, bold, label) = found.destructured
        when {
            code.isNotEmpty() -> withStyle(SpanStyle(fontFamily = FontFamily.Monospace, color = Ink.busy, background = Color.Black.copy(alpha = 0.35f))) { append(code) }
            bold.isNotEmpty() -> withStyle(SpanStyle(fontWeight = FontWeight.Bold)) { append(styled(bold)) }
            else -> withStyle(SpanStyle(color = Ink.info)) { append(label) }
        }
        from = found.range.last + 1
    }
    append(text.substring(from))
}

private fun sign(tool: String): ImageVector? = when (tool) {
    "Bash" -> Icons.Rounded.Terminal
    "Read" -> Icons.Rounded.Description
    "Write" -> Icons.AutoMirrored.Rounded.NoteAdd
    "Edit", "MultiEdit", "NotebookEdit" -> Icons.Rounded.Edit
    "Grep", "Glob", "ToolSearch" -> Icons.Rounded.Search
    "WebFetch", "WebSearch" -> Icons.Rounded.Language
    "Task", "Agent" -> Icons.Rounded.SmartToy
    "Told", "SendMessage" -> Icons.AutoMirrored.Rounded.Send
    else -> null
}

@Composable
fun Tool(use: Part.Use, modifier: Modifier = Modifier, open: Boolean = false, act: (() -> Unit)? = null) {
    Row(
        modifier.fillMaxWidth().then(if (act == null) Modifier else Modifier.clip(Ink.row).clickable(onClickLabel = if (open) "Collapse" else "Expand", onClick = act).heightIn(min = 48.dp)).padding(vertical = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        val icon = sign(use.tool)
        Icon(icon ?: Icons.Rounded.Build, use.tool, Modifier.size(16.dp), tint = Ink.dim)
        if (icon == null) Text(use.tool.removePrefix("mcp__").substringAfterLast("__"), color = Ink.busy, fontSize = 12.sp, maxLines = 1)
        Text(use.arg, color = Ink.dim, fontSize = 12.sp, lineHeight = 17.sp, fontFamily = FontFamily.Monospace, maxLines = if (open) Int.MAX_VALUE else 1, overflow = TextOverflow.MiddleEllipsis, modifier = Modifier.weight(1f))
    }
}

@Composable
private fun Said(say: Part.Say) {
    Row(Modifier.fillMaxWidth().padding(start = (say.depth * 14).dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        if (say.mark.isNotEmpty()) Text(say.mark, color = Ink.busy, fontSize = 14.sp, lineHeight = 20.sp)
        val shown = remember(say.text) { styled(say.text) }
        Text(shown, color = Ink.fg, fontSize = if (say.head) 16.sp else 14.sp, lineHeight = 20.sp, fontWeight = if (say.head) FontWeight.SemiBold else FontWeight.Normal, modifier = Modifier.weight(1f))
    }
}

@Composable
fun Prose(parts: List<Part>, modifier: Modifier = Modifier) {
    var opened by rememberSaveable { mutableStateOf(listOf<Int>()) }
    SelectionContainer(modifier) {
        Column {
            parts.forEachIndexed { at, part ->
                val gap = when {
                    at == 0 -> 0
                    part is Part.Use && parts[at - 1] is Part.Use -> 0
                    part is Part.Say && part.mark.isNotEmpty() -> 4
                    else -> 8
                }
                Column(Modifier.padding(top = gap.dp)) {
                    when (part) {
                        is Part.Use -> Tool(part, open = at in opened) { opened = if (at in opened) opened - at else opened + at }
                        is Part.Fence -> Code(part.lang, part.body)
                        is Part.Say -> Said(part)
                    }
                }
            }
        }
    }
}

@Composable
fun Prose(text: String, root: String, modifier: Modifier = Modifier) {
    Prose(remember(text, root) { parts(text, root) }, modifier)
}
