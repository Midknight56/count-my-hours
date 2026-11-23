package com.midknightltd.countmyhours.ui

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.Surface
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import com.midknightltd.countmyhours.data.*
import com.midknightltd.countmyhours.logic.*

@Composable
fun HomeScreen(core: Core, nav: NavState) {
    val loadProblem by core.loadProblem.collectAsState()
    val workspace by core.workspace.collectAsState()
    var offset by rememberSaveable(workspace.record?.id) { mutableIntStateOf(0) }
    ScreenFrame(title = S("s03.title"), modifier = Modifier.testTag("home-screen")) {
        if (loadProblem != null) {
            ErrorLine(S("err.load"))
            ActionButton(text = S("common.retry"), primary = true, onClick = { core.reload() })
        } else {
            val settings = core.hoursSettings()
            if (settings != null) {
                val today = core.today()
                val current = weekOf(today, settings.weekStart)
                val first = addDays(current, offset * 7)
                val last = addDays(first, 6)
                val period = settings.period(today)
                val shifts = core.shiftRecords().map { it.shift }.filterNot { it.flag("struck") }
                val worked = shifts.filterNot { it.flag("planned") }.flatMap { splitShiftDays(it).orEmpty().entries }
                fun logged(start: String, end: String) = hours(worked.filter { it.key in start..end }.sumOf { it.value })
                ActionButton(text = S("s03.add_shift"), primary = true, onClick = { nav.to(Screen.AddShift) })
                ActionButton(text = S("s03.check_stub"), onClick = { nav.to(Screen.StubCheck) })
                CardBox {
                    Column(verticalArrangement = Arrangement.spacedBy(Tokens.inner)) {
                        HoursText(S("s03.week_hours") + "  " + logged(current, addDays(current, 6)))
                        if (period != null) {
                            HoursText(S("s03.period_hours") + "  " + logged(period.start, period.end))
                            HoursText(S("s03.next_payday") + "  " + formatDay(period.end))
                        }
                    }
                }
                SectionTitle(formatWeekOf(first))
                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(Tokens.inner)) {
                    for (index in 0..6) {
                        val day = addDays(first, index)
                        Surface(shape = RoundedCornerShape(Tokens.corner), color = Tokens.p.surface) {
                            androidx.compose.material3.Text(
                                text = S("s03.day_hours", "day" to formatDay(day), "hours" to logged(day, day)),
                                modifier = Modifier.padding(Tokens.gap),
                                style = Type.smallBold,
                            )
                        }
                    }
                }
                ActionButton(text = S("s03.previous_week"), onClick = { offset-- })
                ActionButton(text = S("s03.next_week"), onClick = { offset++ })
                val active = shifts.filter { row -> splitShiftDays(row).orEmpty().keys.any { it in first..last } }
                if (active.isEmpty()) HoursText(S("s03.empty"))
                for (shift in active) {
                    val label = shiftLabel(shift) + if (shift.flag("planned")) "  " + S("s06.planned") else ""
                    ActionButton(text = label, onClick = { nav.to(Screen.Shift(shift.word("id").orEmpty())) })
                }
                ActionButton(text = S("s03.schedule"), onClick = { nav.to(Screen.Schedule) })
                ActionButton(text = S("s07.title"), onClick = { nav.to(Screen.PayStubs) })
                ActionButton(text = S("s11.title"), onClick = { nav.to(Screen.Record) })
                ActionButton(text = S("s12.title"), onClick = { nav.to(Screen.Rules) })
            } else HoursText(S("s03.empty"))
        }
    }
}
