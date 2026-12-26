package no.slytech.slyed

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshots.SnapshotStateList
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathMeasure
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onPlaced
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

class Ball(val task: String, val queued: Int) {
    var born = 0L
}

private const val FLIGHT = 1_600_000_000L
private const val STAGGER = 220_000_000L
private const val KEPT = 2
private const val HUB = " hub"

fun tone(state: String): Color = when (state.lowercase()) {
    "doing", "running", "work", "working" -> Ink.busy
    "review", "testing", "retest", "serve", "land" -> Ink.info
    "done", "passed" -> Ink.good
    "blocked", "failed" -> Ink.bad
    "revise", "waiting" -> Ink.warn
    else -> Ink.dim
}

private fun DrawScope.route(spot: Offset, hub: Offset): Path {
    val bend = 10.dp.toPx()
    return Path().apply {
        moveTo(spot.x, spot.y)
        lineTo(hub.x + bend, spot.y)
        quadraticTo(hub.x, spot.y, hub.x, spot.y + bend)
        lineTo(hub.x, hub.y)
    }
}

private fun DrawScope.glow(at: Offset, radius: Float, tint: Color, strength: Float) {
    drawCircle(Brush.radialGradient(listOf(tint.copy(alpha = strength), Color.Transparent), at, radius), radius, at)
}

@Composable
fun Racks(tasks: List<Mod>, balls: SnapshotStateList<Ball>, pick: (String) -> Unit) {
    val spots = remember { mutableStateMapOf<String, Offset>() }
    val field = remember { arrayOfNulls<LayoutCoordinates>(1) }
    var now by remember { mutableLongStateOf(0L) }
    var unfolded by rememberSaveable { mutableStateOf(listOf<String>()) }
    val flying by remember { derivedStateOf { balls.isNotEmpty() } }
    val lanes = tasks.groupBy { it.lane }.toSortedMap()

    LaunchedEffect(flying) {
        while (balls.isNotEmpty()) {
            withFrameNanos { frame ->
                balls.forEach { if (it.born == 0L) it.born = frame + it.queued * STAGGER }
                balls.removeAll { frame - it.born > FLIGHT }
                now = frame
            }
        }
    }

    fun Modifier.spot(ids: List<String>) = onGloballyPositioned { at ->
        field[0]?.takeIf { it.isAttached }?.let { root ->
            val place = root.localPositionOf(at, Offset(0f, at.size.height / 2f))
            ids.forEach { spots[it] = place }
        }
    }

    Column(
        Modifier
            .fillMaxWidth()
            .onPlaced { field[0] = it }
            .drawWithContent {
                drawContent()
                val base = spots[HUB] ?: return@drawWithContent
                val hub = Offset(10.dp.toPx(), base.y)
                val wire = Stroke(2.dp.toPx(), cap = StrokeCap.Round)
                val shown = tasks.map { it.id }.toSet()
                spots.filterKeys { it in shown }.values.distinct().forEach { drawPath(route(it, hub), Ink.line, style = wire) }
                val arriving = balls.maxOfOrNull { ball ->
                    val share = (now - ball.born).toFloat() / FLIGHT
                    if (ball.born == 0L || share !in 0.75f..1f) 0f else (share - 0.75f) * 4f
                } ?: 0f
                if (arriving > 0f) glow(hub, (12 + 10 * arriving).dp.toPx(), Ink.accent, 0.8f * arriving)
                drawCircle(Ink.accent, 7.dp.toPx(), hub)
                drawCircle(Ink.deep, 3.dp.toPx(), hub)
                balls.forEach { ball ->
                    val share = (now - ball.born).toFloat() / FLIGHT
                    val task = tasks.firstOrNull { it.id == ball.task }
                    val spot = spots[ball.task]
                    if (ball.born == 0L || share !in 0f..1f || task == null || spot == null) return@forEach
                    val tint = tone(task.state).let { if (it == Ink.dim) Ink.fg else it }
                    val measure = PathMeasure().apply { setPath(route(spot, hub), false) }
                    val eased = share * share * (3f - 2f * share)
                    for (tail in 5 downTo 1) {
                        drawCircle(tint.copy(alpha = 0.4f - tail * 0.065f), (4.5f - tail * 0.5f).dp.toPx(), measure.getPosition(measure.length * (eased - tail * 0.022f).coerceAtLeast(0f)))
                    }
                    val head = measure.getPosition(measure.length * eased)
                    glow(head, 10.dp.toPx(), tint, 0.85f)
                    drawCircle(tint, 4.5.dp.toPx(), head)
                    drawCircle(Color.White, 2.dp.toPx(), head)
                }
            }
            .padding(start = 28.dp)
            .animateContentSize(),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        lanes.forEach { (lane, held) -> key(lane) {
            val done = held.filter { it.state.lowercase() == "done" }
            val folded = if (lane in unfolded) emptyList() else done.drop(KEPT)
            Head(lane.ifEmpty { "no lane" }, Modifier.padding(start = 4.dp))
            (held - done.toSet() + (done - folded.toSet())).forEach { task -> key(task.id) { Module(task, Modifier.spot(listOf(task.id))) { pick(task.id) } } }
            if (folded.isNotEmpty()) Box(Modifier.spot(folded.map { it.id })) { Idea("+${folded.size} done") { unfolded = unfolded + lane } }
        } }
        Row(Modifier.spot(listOf(HUB)).height(40.dp), verticalAlignment = Alignment.CenterVertically) {
            Head("Integration", Modifier.padding(start = 4.dp))
        }
    }
}

@Composable
fun Lamp(tint: Color) {
    Canvas(Modifier.size(10.dp)) {
        glow(center, size.width * 1.4f, tint, 0.6f)
        drawCircle(tint, size.width * 0.4f)
    }
}

@Composable
private fun Module(task: Mod, modifier: Modifier, act: () -> Unit) {
    val tint by animateColorAsState(tone(task.state), label = "lamp")
    Tile(modifier, act = act) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Lamp(tint)
            Text(listOf(task.state.ifEmpty { "unknown" }, task.agent).filter { it.isNotEmpty() }.joinToString("  ·  "), color = tint, fontSize = 12.sp, fontWeight = FontWeight.Medium, maxLines = 1, modifier = Modifier.weight(1f), overflow = TextOverflow.Ellipsis)
            Text("#${task.id}", color = Ink.dim, fontSize = 12.sp, maxLines = 1)
        }
        Text(task.title, color = Ink.fg, fontSize = 14.sp, lineHeight = 20.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
    }
}
