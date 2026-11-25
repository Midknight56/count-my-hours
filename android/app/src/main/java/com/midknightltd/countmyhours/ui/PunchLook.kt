package com.midknightltd.countmyhours.ui

import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.runtime.setValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.role
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontVariation
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.midknightltd.countmyhours.R

// Count My Hours' own look (24 Nov 2026 redesign): its fonts, its own colour roles and the punch card parts.

/** The redesign's own colour roles, generated from shared/tables/theme.json (GeneratedCmhTheme, app/build.gradle.kts). */
internal data class CmhColors(val punch: Color, val punchInk: Color, val punchGap: Color) {
    /** The card's edge: its ink on a light page, its own colour on a dark one. */
    @Composable
    fun edge(): Color = if (Tokens.p.dark) punch else punchInk

    companion object {
        /** A theme file without these roles: shared roles stand in. */
        fun fallback(p: Palette) = CmhColors(p.surface, p.text, p.error)

        val current: CmhColors @Composable get() {
            val p = Tokens.p
            return (if (p.dark) GeneratedCmhTheme.dark ?: GeneratedCmhTheme.light else GeneratedCmhTheme.light) ?: fallback(p)
        }
    }
}

/** The bundled fonts (SIL Open Font License 1.1, listed in NOTICE). Both are variable fonts, set by weight. */
internal object CmhFonts {
    private fun variable(res: Int, weight: Int) =
        Font(res, FontWeight(weight), variationSettings = FontVariation.Settings(FontVariation.weight(weight)))

    val sans = FontFamily(
        variable(R.font.schibstedgrotesk, 400), variable(R.font.schibstedgrotesk, 500), variable(R.font.schibstedgrotesk, 600),
        variable(R.font.schibstedgrotesk, 700), variable(R.font.schibstedgrotesk, 800),
    )
    val mono = FontFamily(
        variable(R.font.splinesansmono, 400), variable(R.font.splinesansmono, 500), variable(R.font.splinesansmono, 600),
        variable(R.font.splinesansmono, 700),
    )
}

private val CardRadius = 14.dp
private val CutSize = 26.dp

/** The punch card's outline: rounded, with the top right corner cut off on a diagonal. */
private object PunchShape : Shape {
    override fun createOutline(size: Size, layoutDirection: LayoutDirection, density: Density): Outline {
        val r = with(density) { CardRadius.toPx() }
        val cut = with(density) { CutSize.toPx() }
        val w = size.width
        val h = size.height
        return Outline.Generic(Path().apply {
            moveTo(r, 0f)
            lineTo(w - cut, 0f)
            lineTo(w, cut)
            lineTo(w, h - r)
            arcTo(Rect(w - 2 * r, h - 2 * r, w, h), 0f, 90f, false)
            lineTo(r, h)
            arcTo(Rect(0f, h - 2 * r, 2 * r, h), 90f, 90f, false)
            lineTo(0f, r)
            arcTo(Rect(0f, 0f, 2 * r, 2 * r), 180f, 90f, false)
            close()
        })
    }
}

/** The punch card: the card colour, a clipped top right corner and an ink edge. It is card coloured in dark mode too. */
@Composable
internal fun PunchCard(modifier: Modifier = Modifier, tag: String = "punch-card", content: @Composable ColumnScope.() -> Unit) {
    val cmh = CmhColors.current
    Column(
        modifier = modifier.fillMaxWidth().testTag(tag).clip(PunchShape).background(cmh.punch)
            .border(2.dp, cmh.edge(), PunchShape).padding(start = 16.dp, end = 16.dp, top = 10.dp, bottom = 16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
        content = content,
    )
}

/** What a day's hole shows: worked (punched), short (a dashed coral ring) or open (an empty ring). */
internal enum class Hole { Worked, Short, Open }

/** One hole, 32 dp. Shape and colour both say the state: a filled disc, a dashed coral ring, a plain ring. */
@Composable
internal fun HoleMark(hole: Hole, modifier: Modifier = Modifier) {
    val cmh = CmhColors.current
    val ring = androidx.compose.ui.graphics.lerp(cmh.punch, cmh.punchInk, 0.6f)
    val accent = Tokens.p.accent
    Canvas(modifier.size(32.dp).testTag("hole-" + hole.name.lowercase())) {
        val stroke = 2.dp.toPx()
        when (hole) {
            Hole.Worked -> drawCircle(cmh.punchInk)
            Hole.Open -> drawCircle(ring, radius = size.minDimension / 2 - stroke / 2, style = Stroke(stroke))
            Hole.Short -> drawCircle(
                accent, radius = size.minDimension / 2 - stroke / 2,
                style = Stroke(stroke, pathEffect = PathEffect.dashPathEffect(floatArrayOf(5.dp.toPx(), 4.dp.toPx()))),
            )
        }
    }
}

/** The week's seven days over their holes. Seven in a row; four to a row at the larger font sizes. */
@Composable
internal fun WeekHoles(days: List<Pair<String, Hole>>, descriptions: List<String>) {
    val cmh = CmhColors.current
    val large = LocalDensity.current.fontScale > 1.3f
    val perRow = if (large) 4 else 7
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        for (row in days.indices.chunked(perRow)) {
            Row(Modifier.fillMaxWidth()) {
                for (i in row) {
                    Column(
                        Modifier.weight(1f).testTag("punch-day").androidSemantics(descriptions[i]),
                        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        Text(days[i].first, style = Type.smallBold.copy(color = cmh.punchInk))
                        HoleMark(days[i].second)
                    }
                }
                // A short last row keeps its columns the width of the others.
                repeat(perRow - row.size) { androidx.compose.foundation.layout.Spacer(Modifier.weight(1f)) }
            }
        }
    }
}

private fun Modifier.androidSemantics(description: String): Modifier = this.then(
    Modifier.semantics(mergeDescendants = true) { contentDescription = description },
)

/** The week's hours, big, in the mono face: as large as 56 sp, smaller when the digits and the font size would not fit. */
@Composable
internal fun HeroHours(label: String, value: String, unit: String) {
    val cmh = CmhColors.current
    val scale = LocalDensity.current.fontScale
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val sp = minOf(56f, maxWidth.value / (value.length * 0.62f * 1.1f * scale))
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(label, style = Type.smallBold.copy(color = cmh.punchInk))
            FlowRow(verticalArrangement = Arrangement.Bottom, itemVerticalAlignment = Alignment.Bottom) {
                Text(
                    value, softWrap = false, maxLines = 1, modifier = Modifier.testTag("punch-hours"),
                    style = TextStyle(fontFamily = CmhFonts.mono, fontWeight = FontWeight.SemiBold, fontSize = sp.sp, lineHeight = sp.sp, color = cmh.punchInk),
                )
                Text(" $unit", style = Type.bodyBold.copy(color = cmh.punchInk))
            }
        }
    }
}

/** The tear line: a dashed rule across the card. */
@Composable
internal fun TearRule() {
    val cmh = CmhColors.current
    val color = androidx.compose.ui.graphics.lerp(cmh.punch, cmh.punchInk, 0.5f)
    Canvas(Modifier.fillMaxWidth().height(2.dp).testTag("tear-rule")) {
        drawLine(color, Offset(0f, size.height / 2), Offset(size.width, size.height / 2), strokeWidth = 2.dp.toPx(),
            pathEffect = PathEffect.dashPathEffect(floatArrayOf(6.dp.toPx(), 4.dp.toPx())))
    }
}

/** A label at the left and its value at the right, in the mono face; the value drops under the label when there is no room. */
@Composable
internal fun PunchLine(label: String, value: String) {
    val cmh = CmhColors.current
    FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, itemVerticalAlignment = Alignment.Bottom) {
        Text(label, style = Type.body.copy(color = cmh.punchInk))
        Text(value, style = Type.money.copy(color = cmh.punchInk))
    }
}

/** A bar of punched slots, as long as `share` (0 to 1) of its width. The words beside it say the numbers. */
@Composable
internal fun SlotBar(share: Float, modifier: Modifier = Modifier) {
    val cmh = CmhColors.current
    Canvas(modifier.fillMaxWidth().height(14.dp).testTag("slot-bar")) {
        val slot = 8.dp.toPx()
        val gap = 3.dp.toPx()
        val end = size.width * share.coerceIn(0f, 1f)
        var x = 0f
        while (x < end) {
            drawRect(cmh.punchInk, Offset(x, 0f), Size(minOf(slot, end - x), size.height))
            x += slot + gap
        }
    }
}

/** The gap in a dashed coral box with the error icon and its words. */
@Composable
internal fun GapBox(words: String) {
    val cmh = CmhColors.current
    val accent = Tokens.p.accent
    Row(
        Modifier.fillMaxWidth().testTag("gap-box").drawBehind {
            val stroke = 2.dp.toPx()
            drawRoundRect(accent, topLeft = Offset(stroke / 2, stroke / 2), size = Size(size.width - stroke, size.height - stroke),
                cornerRadius = androidx.compose.ui.geometry.CornerRadius(Tokens.corner.toPx()),
                style = Stroke(stroke, pathEffect = PathEffect.dashPathEffect(floatArrayOf(6.dp.toPx(), 4.dp.toPx()))))
        }.padding(horizontal = 14.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        AppIcon("error", tint = cmh.punchGap)
        Text(words, style = TextStyle(fontFamily = CmhFonts.mono, fontWeight = FontWeight.Bold, fontSize = 22.sp, lineHeight = 26.sp, color = cmh.punchGap),
            modifier = Modifier.weight(1f, fill = false))
    }
}

/** The hairline between two rows of a card. */
@Composable
private fun RowRule() {
    Spacer(Modifier.fillMaxWidth().height(1.dp).background(Tokens.p.hair))
}

/**
 * A row of a punch card that opens something: its icon and label at the left, its value at the right in the mono face
 * (the value drops under the label when there is no room). The whole row is the target.
 */
@Composable
internal fun PunchRow(icon: String, label: String, value: String, modifier: Modifier = Modifier, divider: Boolean = true, onClick: () -> Unit) {
    val cmh = CmhColors.current
    Column(Modifier.fillMaxWidth()) {
        if (divider) RowRule()
        FlowRow(
            modifier.fillMaxWidth().heightIn(min = 52.dp).semantics(mergeDescendants = true) { role = Role.Button }
                .clickable(onClick = onClick).padding(vertical = 6.dp),
            horizontalArrangement = Arrangement.SpaceBetween, itemVerticalAlignment = Alignment.CenterVertically,
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                AppIcon(icon, tint = cmh.punchInk)
                Text(label, style = Type.bodyBold.copy(color = cmh.punchInk))
            }
            Text(value, style = Type.money.copy(color = cmh.punchInk))
        }
    }
}

/** A row of a punch card that is typed into: the icon and label at the left, the number at the right over a line. */
@Composable
internal fun PunchFieldRow(icon: String, label: String, value: String, set: (String) -> Unit, keyboard: KeyboardOptions, divider: Boolean = true) {
    val cmh = CmhColors.current
    Column(Modifier.fillMaxWidth()) {
        if (divider) RowRule()
        FlowRow(
            Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(vertical = 4.dp),
            horizontalArrangement = Arrangement.SpaceBetween, itemVerticalAlignment = Alignment.CenterVertically,
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                AppIcon(icon, tint = cmh.punchInk)
                Text(label, style = Type.bodyBold.copy(color = cmh.punchInk))
            }
            // On focus the whole value is selected, so typing replaces it (typing 30 into "0" gave 300).
            var field by remember { mutableStateOf(TextFieldValue(value)) }
            var focused by remember { mutableStateOf(false) }
            val current = if (field.text == value) field else TextFieldValue(value, TextRange(value.length))
            // After the tap has placed its caret.
            LaunchedEffect(focused) { if (focused) field = TextFieldValue(value, TextRange(0, value.length)) }
            BasicTextField(
                value = current, onValueChange = { field = it; if (it.text != value) set(it.text) }, singleLine = true, keyboardOptions = keyboard,
                textStyle = Type.money.copy(color = cmh.punchInk, textAlign = TextAlign.End),
                cursorBrush = SolidColor(cmh.punchInk),
                modifier = Modifier.width(96.dp).heightIn(min = 44.dp).onFocusChanged { focused = it.isFocused }.semantics { contentDescription = label },
                decorationBox = { inner ->
                    Column(Modifier.heightIn(min = 44.dp), verticalArrangement = Arrangement.Center) {
                        inner()
                        Spacer(Modifier.height(2.dp).fillMaxWidth().background(cmh.punchInk))
                    }
                },
            )
        }
    }
}
