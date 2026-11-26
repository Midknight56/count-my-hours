package com.midknightltd.countmyhours.ui

import kotlinx.serialization.json.JsonObject
import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.*
import com.midknightltd.countmyhours.data.*
import com.midknightltd.countmyhours.logic.*
import com.midknightltd.hybridkit.gate.GateState
import com.midknightltd.hybridkit.guard.LeftOut
import kotlinx.coroutines.launch

@Composable
fun ScheduleScreen(core: Core, nav: NavState) {
    val workspace by core.workspace.collectAsState()
    val ws = workspace.record?.id
    val gate by core.gate.state.collectAsState()
    val scope = rememberCoroutineScope()
    val today = core.today()
    var name by remember(ws) { mutableStateOf(core.hoursNames()["name_on_schedule"].orEmpty()) }
    var photo by remember(ws) { mutableStateOf<HoursPhoto?>(null) }
    var rows by remember(ws) { mutableStateOf<Map<Int, Pair<String, ShiftFields>>>(emptyMap()) }
    var source by remember(ws) { mutableStateOf<String?>(null) }
    var leftOut by remember(ws) { mutableStateOf<List<LeftOut>>(emptyList()) }
    var busy by remember { mutableStateOf(false) }
    var messageKey by remember { mutableStateOf<String?>(null) }
    val camera = rememberHoursCamera {
        photo = it
        rows = emptyMap()
        source = null
        leftOut = emptyList()
        messageKey = if (it == null) "s06.missed" else null
    }
    ScreenFrame(title = S("s06.title"), onBack = { nav.back() }, task = true) {
        if (gate is GateState.Ready || busy) {
            HoursField(S("s06.name"), name, { name = it })
            ActionButton(text = S("s06.camera"), enabled = !busy, onClick = camera.capture)
            ActionButton(text = S("s08.photo"), enabled = !busy, onClick = camera.pick)
            ActionButton(text = S("s06.read"), primary = true, enabled = !busy && photo != null && name.isNotBlank(), onClick = {
                val image = photo ?: return@ActionButton
                val person = name
                busy = true
                rows = emptyMap()
                source = null
                leftOut = emptyList()
                scope.launch {
                    try {
                        val found = core.readScheduleWithSource(person, image.bitmap)
                        if (core.workspace.value.record?.id == ws) {
                            rows = found?.value.orEmpty().mapIndexed { index, row ->
                                index to (row.word("day").orEmpty() to scheduleFields(row, today))
                            }.toMap()
                            source = found?.source
                            leftOut = found?.leftOut.orEmpty()
                            messageKey = if (rows.isEmpty()) "s06.missed" else null
                        }
                    } finally { busy = false }
                }
            })
        } else HoursText(S("s06.no_model"))
        ReadModelCard(core, gate, onType = { nav.to(Screen.AddShift) })
        if (busy) WaitCard(S("common.reading"))
        messageKey?.takeUnless { gate !is GateState.Ready && it == "s06.missed" }?.let { ErrorLine(S(it)) }
        LeftOutRows(leftOut, "days", "day")
        SourceChip(source)
        for ((index, named) in rows) {
            val (day, row) = named
            key(index) {
                CardBox {
                    Column {
                        if (row.start.isBlank() || row.end.isBlank())
                            HoursText(S("s06.enter_times", "day" to displayWords(day)))
                        ShiftEditor(row, "s04", today) { rows = rows + (index to (day to it)) }
                        ActionButton(text = S("s06.confirm"), enabled = !busy, onClick = {
                            val shift = row.proposal()
                            if (shift == null) messageKey = "s04.bad_shift"
                            else if (core.saveShift(shift, "schedule", planned = true) == null) messageKey = "err.save"
                            else {
                                rows = rows - index
                                messageKey = null
                            }
                        })
                    }
                }
            }
        }
        for ((shift) in core.shiftRecords().filter { it.shift.flag("planned") && !it.shift.flag("struck") }) {
            val id = shift.word("id").orEmpty()
            CardBox {
                Column {
                    HoursText(shiftLabel(shift))
                    HoursText(S("s06.planned"))
                    if (shift.word("end").orEmpty().take(10) < today) {
                        ActionButton(text = S("s06.worked"), onClick = {
                            if (!core.workedAsPlanned(id)) messageKey = "err.save"
                        })
                    }
                    ActionButton(text = S("s06.edit"), onClick = { nav.to(Screen.Shift(id, edit = true)) })
                }
            }
        }
        ActionButton(text = S("s06.type"), onClick = { nav.to(Screen.AddShift) })
    }
}

/** One read schedule row as the fields the person confirms. An empty date is theirs to pick. */
internal fun scheduleFields(row: JsonObject, today: String) = ShiftFields(
    scheduleDate(row.word("day").orEmpty(), today).orEmpty(), row.word("start").orEmpty(), row.word("end").orEmpty(),
)
