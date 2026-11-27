package com.midknightltd.countmyhours.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.midknightltd.countmyhours.data.*
import com.midknightltd.countmyhours.logic.*

private val weekdayKeys = listOf("s02.sunday", "s02.monday", "s02.tuesday", "s02.wednesday", "s02.thursday", "s02.friday", "s02.saturday")

/** An arrow of the week line: a 44 dp target with an icon, named for a screen reader. */
@Composable
private fun WeekStep(icon: String, name: String, onClick: () -> Unit) {
    Box(
        Modifier.size(44.dp).testTag("week-step-$icon").semantics { contentDescription = name; role = Role.Button }.clickable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) { AppIcon(icon, tint = CmhColors.current.punchInk) }
}

/**
 * Week: the punch card. One card holds the week line, seven holes (a worked day is punched, a day in a short paid
 * period is a dashed coral ring, so shape and colour both say it), the week's hours in the mono face, a tear line, then
 * the pay period and payday. Then Add a shift, the two other starts, and the week's shifts as one list.
 */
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
                val shifts = core.shiftRecords().map { it.shift }.filterNot { it.flag("struck") }
                val opening = openingWeek(today, shifts.flatMap { splitShiftDays(it).orEmpty().keys }) { weekOf(it, settings.weekStart) }
                val first = addDays(opening, offset * 7)
                val last = addDays(first, 6)
                val days = (0..6).map { addDays(first, it) }
                // The pay period of the week shown, as the hours on the card are the week shown.
                val period = settings.period(first)
                val worked = shifts.filterNot { it.flag("planned") }.flatMap { splitShiftDays(it).orEmpty().entries }
                val minutesOn = worked.groupBy({ it.key }, { it.value }).mapValues { it.value.sum() }
                fun logged(start: String, end: String) = hours(worked.filter { it.key in start..end }.sumOf { it.value })
                // A stub of this week that came out short: its last worked day in the week shows the dashed ring.
                val short = core.stubRecords().any { stub ->
                    stubPeriod(stub)?.let { it.start <= last && it.end >= first } == true && core.hoursReport(stub, settings).gap.state == "short"
                }
                val lastWorked = days.lastOrNull { (minutesOn[it] ?: 0) > 0 }
                PunchCard {
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        WeekStep("chevron_left", S("s03.previous_week")) { offset-- }
                        Text(
                            formatWeekOf(first), modifier = Modifier.weight(1f).testTag("punch-week"), textAlign = TextAlign.Center,
                            style = Type.bodyBold.copy(color = CmhColors.current.punchInk),
                        )
                        WeekStep("chevron_right", S("s03.next_week")) { offset++ }
                    }
                    WeekHoles(
                        days.map { day ->
                            val hole = if (short && day == lastWorked) Hole.Short else if ((minutesOn[day] ?: 0) > 0) Hole.Worked else Hole.Open
                            S(weekdayKeys[weekday(day)]).take(2) to hole
                        },
                        days.map { day -> S("s03.day_hours", "day" to formatDay(day), "hours" to logged(day, day)) },
                    )
                    // The hours of the week shown (the week you browse to), as on the iPhone and the board.
                    HeroHours(S("s03.week_hours"), logged(first, last), "h")
                    TearRule()
                    if (period != null) {
                        PunchLine(S("s03.period_hours"), logged(period.start, period.end) + " h")
                        // The payday is the day after the pay period ends.
                        PunchLine(S("s03.next_payday"), formatDay(addDays(period.end, 1)))
                    }
                }
                ActionButton(text = S("s03.add_shift"), primary = true, icon = "add", onClick = { nav.to(Screen.AddShift) })
                FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(Tokens.gap), verticalArrangement = Arrangement.spacedBy(Tokens.gap)) {
                    ActionButton(text = S("s03.schedule"), onClick = { nav.to(Screen.Schedule) }, modifier = Modifier.weight(1f), kind = ActionKind.Second)
                    ActionButton(text = S("s03.check_stub"), onClick = { nav.to(Screen.StubCheck) }, modifier = Modifier.weight(1f), kind = ActionKind.Second)
                }
                // The week's shifts, the oldest first, as on the iPhone and the board.
                val active = shifts.filter { row -> splitShiftDays(row).orEmpty().keys.any { it in first..last } }
                    .sortedWith(compareBy({ it.word("date").orEmpty() }, { it.word("start").orEmpty() }))
                if (active.isEmpty()) HoursText(S("s03.empty"))
                else ListCard {
                    active.forEachIndexed { index, shift ->
                        ListRow(
                            name = formatDay(shift.word("date").orEmpty()),
                            subStyled = figures(formatTimeRange(shift.word("start").orEmpty(), shift.word("end").orEmpty()) +
                                if (shift.flag("planned")) "  " + S("s06.planned") else "",
                                formatTimeRange(shift.word("start").orEmpty(), shift.word("end").orEmpty())),
                            onClick = { nav.to(Screen.Shift(shift.word("id").orEmpty())) },
                            divider = index > 0,
                            modifier = Modifier.testTag("shift-row"),
                        )
                    }
                }
            } else HoursText(S("s03.empty"))
        }
    }
}

/**
 * The week Week opens on: this week when it holds a shift, else the week of the latest shift up to today, as on web.
 * A future planned shift never moves it forward.
 */
internal fun openingWeek(today: String, shiftDates: Collection<String>, weekOf: (String) -> String): String {
    val thisWeek = weekOf(today)
    val past = shiftDates.filter { it <= today }.sorted()
    if (past.isEmpty() || past.any { it >= thisWeek }) return thisWeek
    return weekOf(past.last())
}
