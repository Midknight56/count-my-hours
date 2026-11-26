package com.midknightltd.countmyhours.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.ui.Modifier
import androidx.compose.runtime.*
import androidx.compose.ui.focus.FocusRequester
import com.midknightltd.countmyhours.data.*
import com.midknightltd.countmyhours.logic.*
import com.midknightltd.hybridkit.gate.GateState
import com.midknightltd.hybridkit.guard.LeftOut
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*

@Composable
fun AddShiftScreen(core: Core, nav: NavState) {
    val scope = rememberCoroutineScope()
    val today = core.today()
    val gate by core.gate.state.collectAsState()
    val online by core.env.signal.online.collectAsState()
    val privateData by core.privateData.collectAsState()
    val needsModel = gate !is GateState.Ready && gate !is GateState.Checking &&
        !(online && privateData.consent?.cloudHelpOn == true && core.cloudOpen())
    var line by remember { mutableStateOf("") }
    var drafts by remember { mutableStateOf(listOf(ShiftFields(today))) }
    var typed by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var messageKey by remember { mutableStateOf<String?>(null) }
    var source by remember { mutableStateOf<String?>(null) }
    var leftOut by remember { mutableStateOf<List<LeftOut>>(emptyList()) }
    val startFocus = remember { FocusRequester() }
    LaunchedEffect(busy, messageKey) {
        if (!busy && messageKey == "s04.could_not_read") startFocus.requestFocus()
    }
    fun save() {
        val rows = drafts.mapNotNull { it.proposal() }
        if (rows.size != drafts.size) messageKey = "s04.bad_shift"
        else if (core.saveShifts(rows, if (typed) "typed" else "picker") == null) messageKey = "err.save"
        else nav.back()
    }
    // A task screen: Save is pinned at the bottom and the tab bar is gone.
    ScreenFrame(title = S("s04.title"), onBack = { nav.back() }, task = true,
        bottom = if (busy) null else ({ ActionButton(text = S("s04.save"), primary = true, modifier = Modifier.fillMaxWidth(), onClick = { save() }) })) {
        HintField(label = S("s04.line"), value = line, onValueChange = { line = it }, placeholder = S("s04.example"))
        FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(Tokens.gap), verticalArrangement = Arrangement.spacedBy(Tokens.gap)) {
        ActionButton(text = S("s04.read"), modifier = Modifier.weight(1f), kind = ActionKind.Second, enabled = !busy && line.isNotBlank(), onClick = {
            val input = line.trim()
            busy = true
            messageKey = null
            source = null
            leftOut = emptyList()
            scope.launch {
                try {
                    val read = try {
                        core.readShiftLine(input, today, hoursZone())
                    } catch (error: CancellationException) {
                        throw error
                    } catch (_: Exception) {
                        ShiftRead(null)
                    }
                    val rows = read.shifts.orEmpty()
                    typed = rows.isNotEmpty()
                    drafts = if (typed) rows.map(ShiftFields::from) else listOf(ShiftFields(today))
                    source = read.source
                    leftOut = read.leftOut
                    if (!typed) messageKey = "s04.could_not_read"
                } finally { busy = false }
            }
        })
        if (typed) ActionButton(text = S("s04.manual"), modifier = Modifier.weight(1f), kind = ActionKind.Second, enabled = !busy, onClick = {
            typed = false
            drafts = listOf(ShiftFields(today))
            messageKey = null
            source = null
            leftOut = emptyList()
        })
        }
        if (needsModel) ReadModelCard(core, gate, onType = { if (!busy) startFocus.requestFocus() })
        if (busy) WaitCard(S("common.reading"))
        else {
            messageKey?.takeUnless { needsModel && it == "s04.could_not_read" }?.let { ErrorLine(S(it)) }
            LeftOutRows(leftOut, "shifts", "day_ref")
            drafts.forEachIndexed { index, fields ->
                key(index) {
                    // The source chip sits inside the first card, as on the board.
                    ShiftEditor(fields, "s04", today, startFocus.takeIf { index == 0 },
                        lead = if (index == 0 && source != null) ({ SourceChip(source) }) else null) { next ->
                        drafts = drafts.mapIndexed { i, row -> if (i == index) next else row }
                    }
                }
            }
        }
    }
}

@Composable
fun ShiftScreen(core: Core, nav: NavState, id: String, edit: Boolean) {
    val workspace by core.workspace.collectAsState()
    val record = remember(workspace, id) { core.shiftRecords().firstOrNull { it.shift.word("id") == id } }
    var editing by remember(id) { mutableStateOf(edit) }
    var confirm by remember(id) { mutableStateOf(false) }
    var messageKey by remember { mutableStateOf<String?>(null) }
    ScreenFrame(title = S("s05.title"), onBack = { nav.back() }, task = true) {
        val row = record?.shift
        if (row == null) {
            HoursText(S("s11.empty"))
            return@ScreenFrame
        }
        var fields by remember(row) { mutableStateOf(ShiftFields.from(row)) }
        var note by remember(row) { mutableStateOf(row.word("note").orEmpty()) }
        val struck = row.flag("struck")
        val planned = row.flag("planned")
        val past = row.word("end").orEmpty().take(10) < core.today()
        HoursText(shiftLabel(row))
        HoursText(S("s05.entered") + "  " + stampLabel(row.word("entered_at").orEmpty()), small = true)
        HoursText(S(when {
            struck -> "s05.deleted"
            planned -> "s06.planned"
            record.revisions.isNotEmpty() -> "s05.edited"
            else -> "s05.logged"
        }))
        if (editing && !struck) {
            ShiftEditor(fields, "s05", core.today()) { fields = it }
            HoursField(S("s05.note"), note, { note = it })
            ActionButton(text = S("s05.save"), primary = true, onClick = {
                val patch = fields.proposal(row)?.with("note" to JsonPrimitive(note))
                if (patch == null) messageKey = "s04.bad_shift"
                else if (core.changeHoursShift(id, patch.filterShiftChanges(past && planned))) {
                    editing = false
                    messageKey = null
                } else messageKey = "err.save"
            })
            ActionButton(text = S("common.cancel"), onClick = {
                fields = ShiftFields.from(row)
                note = row.word("note").orEmpty()
                editing = false
                messageKey = null
            })
        } else {
            row.word("note")?.takeIf(String::isNotBlank)?.let { HoursText(displayWords(it)) }
            if (!struck) {
                if (planned && past) ActionButton(text = S("s06.worked"), onClick = {
                    if (!core.workedAsPlanned(id)) messageKey = "err.save"
                })
                ActionButton(text = S("s05.edit"), onClick = { editing = true })
                ActionButton(text = S("s05.delete"), onClick = { confirm = true })
            }
        }
        messageKey?.let { ErrorLine(S(it)) }
        SectionTitle(S("s05.history"))
        if (record.revisions.isEmpty()) HoursText(S("s05.no_history"))
        for (change in record.revisions) {
            val field = change.word("field").orEmpty()
            CardBox {
                Column {
                    HoursText(recordFieldLabel(field))
                    HoursText(S("range", "start" to revisionValue(field, change["old"]), "end" to revisionValue(field, change["new"])))
                    HoursText(stampLabel(change.word("at").orEmpty()), small = true)
                }
            }
        }
        if (confirm) ThemedDialog(
            onDismissRequest = { confirm = false },
            title = { HoursText(S("s05.delete_prompt")) },
            confirmButton = { QuietButton(text = S("s05.delete"), onClick = {
                confirm = false
                if (!core.changeHoursShift(id, JsonObject(emptyMap()), "delete")) messageKey = "err.save"
            }) },
            dismissButton = { QuietButton(text = S("s05.keep"), onClick = { confirm = false }) },
        )
    }
}

private fun JsonObject.filterShiftChanges(worked: Boolean): JsonObject {
    val fields = filterKeys { it in setOf("date", "start", "end", "unpaid_break_min", "note") }
    return JsonObject(if (worked) fields + ("planned" to JsonPrimitive(false)) else fields)
}

private fun revisionValue(field: String, value: JsonElement?): String {
    val text = recordValue(value)
    return when (field) {
        "date" -> formatDay(text)
        "start", "end" -> stampLabel(text)
        else -> displayWords(text)
    }
}

