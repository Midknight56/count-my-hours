package com.midknightltd.countmyhours.ui

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Intent
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.Row
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.foundation.layout.padding
import androidx.compose.ui.unit.dp
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import com.midknightltd.countmyhours.data.*
import com.midknightltd.countmyhours.logic.*
import com.midknightltd.hybridkit.gate.GateState
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonObject

@Composable
fun PayrollNoteScreen(core: Core, nav: NavState, id: String) {
    val workspace by core.workspace.collectAsState()
    val gate by core.gate.state.collectAsState()
    val online by core.env.signal.online.collectAsState()
    val privateData by core.privateData.collectAsState()
    val needsModel = gate !is GateState.Ready && gate !is GateState.Checking &&
        !(online && privateData.consent?.cloudHelpOn == true && core.cloudOpen())
    val ws = workspace.record?.id
    val settings = remember(workspace) { core.hoursSettings() }
    val stub = remember(workspace, id) { core.stubRecords().firstOrNull { it.word("id") == id } }
    val report = if (settings != null && stub != null) core.hoursReport(stub, settings) else null
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val names = remember(ws) { core.hoursNames() }
    var own by remember(ws, id) { mutableStateOf(names["own_name"].orEmpty()) }
    var employer by remember(ws, id) { mutableStateOf(names["employer_name"].orEmpty()) }
    var template by remember(ws, id) { mutableStateOf<JsonObject?>(null) }
    var source by remember(ws, id) { mutableStateOf<String?>(null) }
    var deviceTimedOut by remember(ws, id) { mutableStateOf(false) }
    var manual by remember(ws, id) { mutableStateOf(false) }
    var edited by remember(ws, id) { mutableStateOf<Pair<String, String>?>(null) }
    var editing by remember(ws, id) { mutableStateOf(false) }
    var sent by remember(ws, id) { mutableStateOf(stub != null && core.payrollNoteSent(id)) }
    var busy by remember { mutableStateOf(false) }
    var status by remember { mutableStateOf<String?>(null) }
    val filled = template?.let { templateRow ->
        report?.let { fillNote(templateRow, it.noteValues(own.trim(), employer.trim())) }
    }
    val note = edited ?: filled?.let { it.word("subject").orEmpty() to it.word("body").orEmpty() }
    val ready = !busy && (filled != null || ((deviceTimedOut || manual) && edited != null)) &&
        note != null && noteExportable(note.first, note.second)

    fun action(key: String, run: () -> Boolean) {
        val ok = runCatching(run).getOrDefault(false)
        core.telemetry.log("payroll_note_action", mapOf("action" to key, "result" to if (ok) "success" else "failed"))
        if (!ok) status = "err.save"
    }

    val kind = report?.gap?.state
    fun copyNote() {
        if (note != null) action("copy") {
            val clipboard = context.getSystemService(ClipboardManager::class.java) ?: return@action false
            clipboard.setPrimaryClip(ClipData.newPlainText(note.first, note.first + "\n\n" + note.second))
            status = "s10.copied"
            true
        }
    }
    fun shareNote() {
        if (note != null) action("share") {
            val send = Intent(Intent.ACTION_SEND).setType("text/plain")
                .putExtra(Intent.EXTRA_SUBJECT, note.first).putExtra(Intent.EXTRA_TEXT, note.second)
            context.startActivity(Intent.createChooser(send, S("s10.share")))
            true
        }
    }
    // A task screen: Copy and Share are pinned at the bottom (Share is the one filled button) once there is a note.
    ScreenFrame(title = S("s10.title"), onBack = { nav.back() }, task = true,
        bottom = if (template != null && kind in setOf("short", "over")) ({
            FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(Tokens.gap), verticalArrangement = Arrangement.spacedBy(Tokens.gap)) {
                ActionButton(text = S("s10.copy"), enabled = ready, icon = "content_copy", modifier = Modifier.weight(1f), kind = ActionKind.Second, onClick = { copyNote() })
                ActionButton(text = S("s10.share"), enabled = ready, icon = "ios_share", modifier = Modifier.weight(1f), onClick = { shareNote() })
            }
        }) else null) {
        if (kind == null || kind !in setOf("short", "over")) {
            HoursText(report?.gap?.line ?: S("s09.cannot_tell"))
            return@ScreenFrame
        }
        // Write is as wide as its words need (the board); what follows it drops under it when there is no room.
        FlowRow(Modifier.fillMaxWidth(), itemVerticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Tokens.gap),
            verticalArrangement = Arrangement.spacedBy(Tokens.gap)) {
            ActionButton(text = S("s10.write"), modifier = Modifier.width(IntrinsicSize.Max), kind = ActionKind.Second, icon = "edit_note", enabled = !busy, onClick = {
                busy = true
                deviceTimedOut = false
                scope.launch {
                    try {
                        val written = core.writePayrollNoteWithSource(kind)
                        if (core.workspace.value.record?.id == ws) {
                            template = written.value
                            source = written.source
                            deviceTimedOut = written.deviceTimedOut
                            edited = null
                            editing = false
                            manual = false
                            status = null
                        }
                    } finally { busy = false }
                }
            })
            SourceChip(source)
        }
        if (busy) WaitCard(S("common.reading"))
        if (deviceTimedOut && !needsModel) ErrorLine(S("s10.device_timeout"))
        if (template != null) {
            HoursField(S("s02.own_name"), own, { own = it; if (!manual) edited = null })
            HoursField(S("s02.employer_name"), employer, { employer = it; if (!manual) edited = null })
            if (note != null) {
                if (editing) {
                    HoursField(S("s10.subject"), note.first, { edited = it to note.second })
                    HoursField(S("s10.body"), note.second, { edited = note.first to it })
                    ActionButton(text = S("common.done"), onClick = { editing = false })
                } else {
                    FieldBox(label = S("s10.subject")) { HoursText(displayWords(note.first)) }
                    FieldBox(label = S("s10.body")) { HoursText(displayWords(note.second), modifier = Modifier.padding(vertical = 12.dp)) }
                }
            }
            if (!ready && !busy) ErrorLine(S("s10.unfilled"))
            FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(Tokens.gap), verticalArrangement = Arrangement.spacedBy(Tokens.gap)) {
                if (!editing) ActionButton(text = S("s10.edit"), enabled = !busy && (note != null || deviceTimedOut), icon = "edit", modifier = Modifier.weight(1f), kind = ActionKind.Second, onClick = {
                    if (note == null) edited = "" to ""
                    editing = true
                    core.telemetry.log("payroll_note_action", mapOf("action" to "edit", "result" to "success"))
                })
                ActionButton(text = S(if (sent) "s10.sent" else "s10.mark_sent"), enabled = ready && !sent, icon = "check", modifier = Modifier.weight(1f), kind = ActionKind.Second, onClick = {
                    action("mark_sent") {
                        sent = core.markPayrollNoteSent(id)
                        if (sent) status = null
                        sent
                    }
                })
            }
        }
        if (needsModel) ReadModelCard(core, gate, onType = {
            if (!busy) {
                template = builtinNote()
                edited = "" to ""
                editing = true
                manual = true
                source = null
                deviceTimedOut = false
                status = null
            }
        })
        status?.let { if (it == "s10.copied") HoursText(S(it)) else ErrorLine(S(it)) }
    }
}

