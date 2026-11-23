package com.midknightltd.countmyhours.ui

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.platform.LocalContext
import com.midknightltd.countmyhours.data.*
import com.midknightltd.countmyhours.logic.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@Composable
fun RecordScreen(core: Core, nav: NavState) {
    val workspace by core.workspace.collectAsState()
    val ws = workspace.record?.id
    val records = remember(workspace) { core.shiftRecords() }
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var pending by rememberSaveable { mutableStateOf<String?>(null) }
    var pendingWorkspace by rememberSaveable { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    var status by remember { mutableStateOf<String?>(null) }

    fun result(format: String, outcome: String) {
        core.telemetry.log("hours_record_export", mapOf("format" to format, "result" to outcome))
        status = when (outcome) {
            "success" -> "export.ready"
            "failed" -> "export.failed"
            else -> null
        }
    }

    val write: (android.net.Uri?) -> Unit = { uri ->
        val format = pending
        val owner = pendingWorkspace
        pending = null
        pendingWorkspace = null
        if (format != null) when {
            uri == null -> result(format, "cancelled")
            owner == null || owner != core.workspace.value.record?.id -> result(format, "blocked")
            else -> {
                busy = true
                val snapshot = core.shiftRecords()
                scope.launch {
                    try {
                        val copy = if (format == "copy") core.copyArchive() else null
                        val saved = withContext(Dispatchers.IO) {
                            val bytes = when (format) {
                                "pdf" -> buildPdf(context, snapshot)
                                "csv" -> buildCsv(snapshot).toByteArray()
                                else -> requireNotNull(copy)
                            }
                            val stream = context.contentResolver.openOutputStream(uri, "wt")
                            stream?.use { it.write(bytes) } != null
                        }
                        result(format, if (saved) "success" else "failed")
                    } catch (cancelled: kotlinx.coroutines.CancellationException) {
                        throw cancelled
                    } catch (_: Exception) {
                        result(format, "failed")
                    } finally { busy = false }
                }
            }
        }
    }
    val pdf = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/pdf"), write)
    val csv = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("text/csv"), write)
    val copy = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json"), write)

    fun export(format: String, launch: () -> Unit) {
        pending = format
        pendingWorkspace = ws
        status = null
        if (runCatching(launch).isFailure) {
            pending = null
            pendingWorkspace = null
            result(format, "failed")
        }
    }

    ScreenFrame(title = S("s11.title"), onBack = { nav.back() }) {
        val enabled = !busy && pending == null && ws != null
        ActionButton(text = S("s11.pdf"), enabled = enabled, onClick = {
            export("pdf") { pdf.launch("count-my-hours-record.pdf") }
        })
        ActionButton(text = S("s11.csv"), enabled = enabled, onClick = {
            export("csv") { csv.launch("count-my-hours-record.csv") }
        })
        ActionButton(text = S("s11.save_copy"), enabled = enabled, onClick = {
            export("copy") { copy.launch(core.copyName()) }
        })
        status?.let { if (it == "export.ready") HoursText(S(it)) else ErrorLine(S(it)) }
        if (records.isEmpty()) HoursText(S("s11.empty"))
        for (record in records) {
            val row = record.shift
            CardBox {
                Column {
                    ActionButton(text = shiftLabel(row), onClick = { nav.to(Screen.Shift(row.word("id").orEmpty())) })
                    HoursText(S("s11.col_entered") + "  " + stampLabel(row.word("entered_at").orEmpty()), small = true)
                    if (row.flag("struck")) HoursText(S("s05.deleted"))
                    else if (row.flag("planned")) HoursText(S("s06.planned"))
                }
            }
        }
    }
}

