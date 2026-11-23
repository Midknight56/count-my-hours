package com.midknightltd.countmyhours.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.*
import com.midknightltd.countmyhours.data.*
import com.midknightltd.countmyhours.logic.*

@Composable
fun VerdictScreen(core: Core, nav: NavState, id: String) {
    val workspace by core.workspace.collectAsState()
    val settings = remember(workspace) { core.hoursSettings() }
    val stub = remember(workspace, id) { core.stubRecords().firstOrNull { it.word("id") == id } }
    ScreenFrame(title = S("s09.title"), onBack = { nav.back() }) {
        if (stub == null || settings == null) {
            HoursText(S("s09.cannot_tell"))
            return@ScreenFrame
        }
        val report = core.hoursReport(stub, settings)
        val gap = report.gap
        report.period?.let { HoursText(formatDateRange(it.start, it.end)) }
        CardBox(raised = true) { HoursText(gap.line) }
        if (gap.state == "cannot_tell") HoursText(S("s09.missing"))
        HoursText(S("s09.logged") + "  " + hours(gap.loggedMinutes))
        gap.paidMinutes?.let { HoursText(S("s09.paid") + "  " + hours(it)) }
        HoursText(S("s09.overtime") + "  " + hours(report.totals.overtimeMinutes))
        HoursText(S("s09.expected") + "  " + amount(gap.expectedGrossCents, settings.currency))
        units(stub.word("gross"), 100)?.let { HoursText(S("s09.gross") + "  " + amount(it, settings.currency)) }
        if (settings.rounding > 0) HoursText(roundingLine(report.rounded, settings.rounding, settings.currency))
        if (report.totals.weeks.isNotEmpty()) SectionTitle(S("s09.weeks"))
        for (week in report.totals.weeks) {
            CardBox {
                Column(verticalArrangement = Arrangement.spacedBy(Tokens.inner)) {
                    HoursText(formatWeekOf(week.start))
                    HoursText(S("s09.regular") + "  " + hours(week.regularMinutes))
                    HoursText(S("s09.overtime") + "  " + hours(week.overtimeMinutes))
                }
            }
        }
        if (gap.state in setOf("short", "over")) {
            ActionButton(text = S("s09.note"), primary = true, onClick = { nav.to(Screen.Note(id)) })
        }
    }
}

