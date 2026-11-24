package com.midknightltd.countmyhours.ui

import androidx.compose.runtime.*
import com.midknightltd.countmyhours.data.*
import com.midknightltd.countmyhours.logic.*

@Composable
fun PayStubsScreen(core: Core, nav: NavState) {
    val workspace by core.workspace.collectAsState()
    val settings = remember(workspace) { core.hoursSettings() }
    val stubs = remember(workspace) { core.stubRecords() }
    ScreenFrame(title = S("s07.title")) {
        ActionButton(text = S("s07.add"), primary = true, icon = "add", onClick = { nav.to(Screen.StubCheck) })
        val period = settings?.period(core.today())
        if (period != null && stubs.none { stubPeriod(it) == period }) {
            CardBox { HoursText(formatDateRange(period.start, period.end) + "  " + S("s07.open")) }
        }
        if (stubs.isEmpty()) HoursText(S("s07.empty"))
        if (settings != null && stubs.isNotEmpty()) ListCard {
            stubs.forEachIndexed { index, stub ->
                val id = stub.word("id").orEmpty()
                val label = stubPeriod(stub)?.let { formatDateRange(it.start, it.end) } ?: S("s07.period")
                val state = core.hoursReport(stub, settings).gap.state
                val status = S(when (state) {
                    "match" -> "s07.match"
                    "short", "over" -> "s07.gap"
                    else -> "s07.open"
                })
                ListRow(name = label, value = status, onClick = { nav.to(Screen.Verdict(id)) }, divider = index > 0)
            }
        }
    }
}

