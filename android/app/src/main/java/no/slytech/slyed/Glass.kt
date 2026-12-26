package no.slytech.slyed

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Shapes
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.material3.pulltorefresh.PullToRefreshDefaults
import androidx.compose.material3.pulltorefresh.rememberPullToRefreshState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.material3.PlainTooltip
import androidx.compose.material3.TextButton
import androidx.compose.material3.TooltipAnchorPosition
import androidx.compose.material3.TooltipBox
import androidx.compose.material3.TooltipDefaults
import androidx.compose.material3.rememberTooltipState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch

object Ink {
    val fg = Color.White.copy(alpha = 0.92f)
    val dim = Color.White.copy(alpha = 0.62f)
    val line = Color.White.copy(alpha = 0.16f)
    val tile = Color.White.copy(alpha = 0.07f)
    val well = Color.Black.copy(alpha = 0.32f)
    val accent = Color(0xFFB4632F)
    val chosen = accent.copy(alpha = 0.3f)
    val deep = Color(0xFF080A12)
    val veil = deep.copy(alpha = 0.88f)
    val good = Color(0xFF6BC78F)
    val bad = Color(0xFFFF7D6E)
    val warn = Color(0xFFEBBD54)
    val info = Color(0xFF57A8F5)
    val busy = Color(0xFFF2A66B)
    val card = RoundedCornerShape(20.dp)
    val row = RoundedCornerShape(14.dp)
    val pill = RoundedCornerShape(50)
    val shapes = Shapes(extraSmall = row, small = row, medium = card, large = card, extraLarge = RoundedCornerShape(28.dp))
    val scheme = darkColorScheme(
        primary = busy,
        onPrimary = deep,
        secondaryContainer = accent.copy(alpha = 0.6f),
        onSecondaryContainer = fg,
        surface = deep,
        onSurface = fg,
        onSurfaceVariant = dim,
        surfaceContainer = Color(0xFF1B1D27),
        surfaceContainerHigh = Color(0xFF22242F),
        outlineVariant = line,
    )

    fun level(level: String): Color = when (level) {
        "full" -> good
        "eased" -> warn
        else -> bad
    }
}

@Composable
fun Backdrop(content: @Composable BoxScope.() -> Unit) {
    MaterialTheme(colorScheme = Ink.scheme, shapes = Ink.shapes, typography = Typography(bodyLarge = TextStyle(fontSize = 14.sp))) {
        Box(Modifier.fillMaxSize().background(Ink.deep)) {
            Canvas(Modifier.fillMaxSize().blur(90.dp)) {
                drawCircle(Ink.accent.copy(alpha = 0.5f), size.width * 0.55f, Offset(size.width * 0.1f, size.height * 0.1f))
                drawCircle(Ink.info.copy(alpha = 0.26f), size.width * 0.6f, Offset(size.width * 0.95f, size.height * 0.48f))
                drawCircle(Ink.busy.copy(alpha = 0.2f), size.width * 0.5f, Offset(size.width * 0.25f, size.height * 0.95f))
            }
            Box(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal)), content = content)
        }
    }
}

@Composable
fun Screen(top: @Composable () -> Unit, bottom: @Composable ColumnScope.() -> Unit = {}, content: @Composable ColumnScope.() -> Unit) {
    Column(Modifier.fillMaxSize().imePadding()) {
        top()
        Column(
            Modifier.fillMaxWidth().weight(1f).graphicsLayer(compositingStrategy = CompositingStrategy.Offscreen).drawWithContent {
                drawContent()
                val edge = 14.dp.toPx() / size.height
                drawRect(Brush.verticalGradient(0f to Color.Transparent, edge to Color.Black, 1f - edge to Color.Black, 1f to Color.Transparent), blendMode = BlendMode.DstIn)
            },
            content = content,
        )
        bottom()
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun Top(title: String, under: String = "", back: (() -> Unit)? = null, acts: @Composable RowScope.() -> Unit = {}) {
    TopAppBar(
        title = {
            Column {
                Text(title, color = Ink.fg, fontSize = 20.sp, lineHeight = 26.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                if (under.isNotEmpty()) Text(under, color = Ink.dim, fontSize = 13.sp, lineHeight = 17.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        },
        navigationIcon = { if (back != null) Act(Icons.AutoMirrored.Rounded.ArrowBack, "Back", act = back) },
        actions = acts,
        colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
    )
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun Act(icon: ImageVector, say: String, modifier: Modifier = Modifier, tint: Color = Ink.fg, enabled: Boolean = true, act: () -> Unit) {
    TooltipBox(TooltipDefaults.rememberTooltipPositionProvider(TooltipAnchorPosition.Above), { PlainTooltip { Text(say) } }, rememberTooltipState()) {
        IconButton(act, modifier, enabled = enabled) {
            Icon(icon, say, Modifier.size(22.dp), tint = if (enabled) tint else tint.copy(alpha = 0.35f))
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun Pull(refresh: suspend () -> Unit, modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit) {
    var pulled by remember { mutableStateOf(false) }
    val state = rememberPullToRefreshState()
    val scope = rememberCoroutineScope()
    PullToRefreshBox(
        isRefreshing = pulled,
        onRefresh = {
            pulled = true
            scope.launch {
                refresh()
                pulled = false
            }
        },
        modifier = modifier.fillMaxSize(),
        state = state,
        indicator = { PullToRefreshDefaults.Indicator(state, pulled, Modifier.align(Alignment.TopCenter), containerColor = Ink.deep, color = Ink.busy) },
        content = content,
    )
}

fun Modifier.glass(shape: RoundedCornerShape = Ink.card, fill: Color = Ink.tile): Modifier =
    clip(shape)
        .background(Brush.verticalGradient(listOf(fill.copy(alpha = fill.alpha * 1.5f), fill)))
        .border(1.dp, Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.22f), Color.White.copy(alpha = 0.05f))), shape)

@Composable
fun Pane(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    Column(modifier.fillMaxWidth().glass().padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp), content = content)
}

@Composable
fun Tile(modifier: Modifier = Modifier, fill: Color = Ink.tile, act: (() -> Unit)? = null, content: @Composable ColumnScope.() -> Unit) {
    Column(
        modifier.fillMaxWidth().glass(Ink.card, fill).then(if (act == null) Modifier else Modifier.clickable(onClick = act)).heightIn(min = 56.dp).padding(horizontal = 14.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(2.dp, Alignment.CenterVertically),
        content = content,
    )
}

@Composable
fun Head(text: String, modifier: Modifier = Modifier) {
    Text(text.uppercase(), color = Ink.dim, fontSize = 12.sp, fontWeight = FontWeight.Medium, letterSpacing = 1.sp, modifier = modifier)
}

@Composable
fun Chip(text: String, tint: Color, modifier: Modifier = Modifier) {
    Text(
        text,
        color = tint,
        fontSize = 12.sp,
        lineHeight = 16.sp,
        fontWeight = FontWeight.SemiBold,
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
        modifier = modifier.clip(CircleShape).background(tint.copy(alpha = 0.18f)).padding(horizontal = 10.dp, vertical = 4.dp),
    )
}

@Composable
fun Count(count: Int) {
    Text(
        "$count",
        color = Ink.deep,
        fontSize = 12.sp,
        lineHeight = 16.sp,
        fontWeight = FontWeight.Bold,
        textAlign = TextAlign.Center,
        modifier = Modifier.clip(CircleShape).background(Ink.warn).widthIn(min = 18.dp).padding(horizontal = 5.dp),
    )
}

@Composable
fun Way(link: Link, quiet: Boolean = false) {
    when {
        link.held -> Chip("wait a minute", Ink.warn)
        link.away -> Chip("reconnecting", Ink.warn)
        quiet -> Unit
        link.using.isEmpty() -> Chip("connecting", Ink.dim)
        else -> Chip(link.using, if (link.using == "local") Ink.good else Ink.info)
    }
}

@Composable
fun Empty(icon: ImageVector, text: String, modifier: Modifier = Modifier, action: String = "", act: () -> Unit = {}) {
    Column(modifier.fillMaxWidth().padding(32.dp), verticalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterVertically), horizontalAlignment = Alignment.CenterHorizontally) {
        Box(Modifier.size(56.dp).glass(Ink.pill), contentAlignment = Alignment.Center) {
            Icon(icon, null, Modifier.size(26.dp), tint = Ink.busy)
        }
        Text(text, color = Ink.dim, fontSize = 14.sp, lineHeight = 20.sp, textAlign = TextAlign.Center)
        if (action.isNotEmpty()) TextButton(act) { Text(action) }
    }
}

@Composable
fun Field(value: String, hint: String, modifier: Modifier = Modifier, mono: Boolean = false, lines: Int = 1, keys: KeyboardOptions = KeyboardOptions.Default, tail: @Composable RowScope.() -> Unit = {}, change: (String) -> Unit) {
    BasicTextField(
        value = value,
        onValueChange = change,
        singleLine = lines == 1,
        maxLines = lines,
        keyboardOptions = keys,
        textStyle = TextStyle(color = Ink.fg, fontSize = 14.sp, fontFamily = if (mono) FontFamily.Monospace else FontFamily.Default),
        cursorBrush = SolidColor(Ink.busy),
        modifier = modifier.fillMaxWidth(),
        decorationBox = { inner ->
            Row(Modifier.heightIn(min = 52.dp).clip(RoundedCornerShape(28.dp)).background(Ink.well).border(1.dp, Ink.line, RoundedCornerShape(28.dp)).padding(start = 20.dp), verticalAlignment = Alignment.Bottom) {
                Box(Modifier.weight(1f).heightIn(min = 52.dp).padding(end = 12.dp, top = 15.dp, bottom = 15.dp), contentAlignment = Alignment.CenterStart) {
                    if (value.isEmpty()) Text(hint, color = Ink.dim, fontSize = 14.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    inner()
                }
                tail()
            }
        },
    )
}

@Composable
fun Ring(share: Int, label: String, tint: Color, size: Dp = 52.dp) {
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        Box(Modifier.size(size), contentAlignment = Alignment.Center) {
            Canvas(Modifier.fillMaxSize().padding(3.dp)) {
                val stroke = Stroke(5.dp.toPx(), cap = StrokeCap.Round)
                drawArc(Ink.line, 135f, 270f, false, size = Size(this.size.width, this.size.height), style = stroke)
                drawArc(tint, 135f, 270f * share.coerceIn(0, 100) / 100f, false, size = Size(this.size.width, this.size.height), style = stroke)
            }
            Text(if (share < 0) "–" else "$share%", color = Ink.fg, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
        }
        Text(label, color = Ink.dim, fontSize = 12.sp, lineHeight = 16.sp, maxLines = 1)
    }
}

@Composable
fun Bar(label: String, share: Int) {
    val tint = if (share >= 90) Ink.bad else if (share >= 70) Ink.warn else Ink.info
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(label, color = Ink.dim, fontSize = 12.sp, lineHeight = 16.sp, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.width(36.dp))
        Box(Modifier.weight(1f).height(4.dp).clip(CircleShape).background(Ink.line)) {
            Box(Modifier.fillMaxHeight().fillMaxWidth(share.coerceIn(0, 100) / 100f).background(tint))
        }
        Text("$share%", color = Ink.fg, fontSize = 12.sp, lineHeight = 16.sp, textAlign = TextAlign.End, modifier = Modifier.width(34.dp))
    }
}

fun brief(path: String): String {
    val parts = path.trimEnd('/').split("/").filter { it.isNotEmpty() }
    return if (parts.size <= 2) path else "…/${parts.takeLast(2).joinToString("/")}"
}
