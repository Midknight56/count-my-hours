package com.midknightltd.countmyhours.ui

import androidx.compose.ui.text.font.FontWeight
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.midknightltd.countmyhours.data.*
import com.midknightltd.countmyhours.logic.*

private val sentenceEnd = Regex("(?<=\\.)\\s+")

/**
 * Verdict: the line shows as its sentences, each on its own line, paid and logged over a bar of their length and the
 * gap in a dashed coral box. Week by week and the totals are list cards. Write to payroll is pinned at the bottom.
 */
@Composable
fun VerdictScreen(core: Core, nav: NavState, id: String) {
    val workspace by core.workspace.collectAsState()
    val settings = remember(workspace) { core.hoursSettings() }
    val stub = remember(workspace, id) { core.stubRecords().firstOrNull { it.word("id") == id } }
    val report = if (stub != null && settings != null) core.hoursReport(stub, settings) else null
    val pinned = report?.gap?.state in setOf("short", "over")
    ScreenFrame(
        title = S("s09.title"), onBack = { nav.back() }, task = true,
        bottom = if (pinned) ({
            ActionButton(text = S("s09.note"), primary = true, icon = "edit_note", modifier = Modifier.fillMaxWidth(), onClick = { nav.to(Screen.Note(id)) })
        }) else null,
    ) {
        if (stub == null || settings == null || report == null) {
            HoursText(S("s09.cannot_tell"))
            return@ScreenFrame
        }
        val gap = report.gap
        report.period?.let { HoursText(formatDateRange(it.start, it.end)) }
        val facts = gap.line.split(sentenceEnd).filter { it.isNotBlank() }
        val bars = gap.paidMinutes != null
        val most = maxOf(gap.loggedMinutes, gap.paidMinutes ?: 0).coerceAtLeast(1)
        val ink = CmhColors.current.punchInk
        PunchCard(tag = "verdict-card") {
            facts.forEachIndexed { index, fact ->
                val verdictLine = Type.title.copy(color = ink)
                if (bars && index < 2) Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(fact, style = verdictLine)
                    SlotBar((if (index == 0) gap.paidMinutes!! else gap.loggedMinutes).toFloat() / most)
                } else if (bars && index == facts.lastIndex) GapBox(fact)
                else Text(fact, style = verdictLine)
            }
        }
        if (gap.state == "cannot_tell") HoursText(S("s09.missing"))
        if (report.totals.weeks.isNotEmpty()) {
            SectionTitle(S("s09.weeks"))
            ListCard {
                report.totals.weeks.forEachIndexed { index, week ->
                    val regular = hours(week.regularMinutes)
                    val over = hours(week.overtimeMinutes)
                    ListRow(
                        name = formatWeekOf(week.start),
                        nameStyle = Type.small.copy(fontWeight = FontWeight.SemiBold),
                        subStyled = figures(S("s09.regular") + " " + regular + "  ·  " + S("s12.overtime") + " " + over, regular, over),
                        divider = index > 0,
                    )
                }
            }
        }
        ListCard {
            // The pay table: plain labels, numbers in the number face, money heavier.
            val label = Type.body
            val number = Type.money
            val money = number.copy(fontWeight = FontWeight.SemiBold)
            ListRow(name = S("s09.regular"), value = hours(report.totals.regularMinutes), nameStyle = label, valueStyle = number)
            ListRow(name = S("s09.overtime"), value = hours(report.totals.overtimeMinutes), divider = true, nameStyle = label, valueStyle = number)
            ListRow(name = S("s09.expected"), value = amount(gap.expectedGrossCents, settings.currency), divider = true, nameStyle = label, valueStyle = money)
            units(stub.word("gross"), 100)?.let { ListRow(name = S("s09.gross"), value = amount(it, settings.currency), divider = true, nameStyle = label, valueStyle = money) }
        }
        if (settings.rounding > 0) HoursText(roundingLine(report.rounded, settings.rounding, settings.currency))
    }
}
