package no.slytech.slyed

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Text
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.time.Instant
import java.time.OffsetDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter

private val clock = DateTimeFormatter.ofPattern("HH:mm").withZone(ZoneId.systemDefault())

fun moment(at: String): Instant = runCatching { OffsetDateTime.parse(at).toInstant() }.getOrDefault(Instant.EPOCH)

fun LazyListScope.feed(latest: List<Happening>, root: String, head: String = "What is happening", trace: (Happening) -> Unit) {
    if (latest.isEmpty()) return
    item("feed") { Head(head, Modifier.padding(start = 4.dp, top = 8.dp)) }
    items(latest, key = { "event:${it.at}\n${it.text}" }) { one ->
        val at = moment(one.at)
        Row(Modifier.animateItem().fillMaxWidth().clip(Ink.row).clickable { trace(one) }.heightIn(min = 48.dp).padding(horizontal = 4.dp, vertical = 8.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(if (at == Instant.EPOCH) one.at else clock.format(at), color = Ink.dim, fontSize = 12.sp, lineHeight = 20.sp, fontFamily = FontFamily.Monospace)
            Text(styled(relative(one.text, root).trim()), color = Ink.fg, fontSize = 14.sp, lineHeight = 20.sp)
        }
    }
}
