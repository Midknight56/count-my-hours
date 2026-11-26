package com.midknightltd.countmyhours.ui

import android.util.Base64
import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.*
import androidx.compose.ui.text.input.KeyboardType
import com.midknightltd.countmyhours.data.*
import com.midknightltd.countmyhours.logic.*
import com.midknightltd.hybridkit.gate.GateState
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*

private val stubLabels = listOf("s08.period_start", "s08.period_end", "s08.regular", "s08.overtime", "s08.rate", "s08.gross")

@Composable
fun StubCheckScreen(core: Core, nav: NavState) {
    val gate by core.gate.state.collectAsState()
    val workspace by core.workspace.collectAsState()
    val ws = workspace.record?.id
    val settings = remember(workspace) { core.hoursSettings() }
    val scope = rememberCoroutineScope()
    var input by remember { mutableStateOf("type") }
    var text by remember { mutableStateOf("") }
    var values by remember(ws) { mutableStateOf<Map<String, String>>(emptyMap()) }
    var quotes by remember(ws) { mutableStateOf<Map<String, String>>(emptyMap()) }
    var rawText by remember(ws) { mutableStateOf<String?>(null) }
    var rawPicture by remember(ws) { mutableStateOf<String?>(null) }
    var side by remember(ws) { mutableStateOf("typed") }
    var source by remember(ws) { mutableStateOf<String?>(null) }
    var messageKey by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }

    fun read(pasted: String?, image: HoursPhoto?) {
        busy = true
        scope.launch {
            try {
                val answer = core.readStubWithSource(pasted, image?.bitmap)
                val checked = answer?.value
                if (core.workspace.value.record?.id != ws) return@launch
                if (checked == null) {
                    messageKey = "s08.no_model"
                    input = "type"
                } else {
                    values = stubFields.mapNotNull { (key, name) ->
                        val value = checked.shape(name)?.word("value") ?: return@mapNotNull null
                        val shown = when {
                            key.startsWith("period_") -> value
                            key.endsWith("_hours") -> (value.toInt() / 60.0).toString()
                            else -> value.toBigDecimal().movePointLeft(2).toPlainString()
                        }
                        key to shown
                    }.toMap()
                    quotes = stubFields.mapNotNull { (key, name) -> checked.shape(name)?.word("quote")?.let { key to it } }.toMap()
                    rawText = pasted
                    rawPicture = image?.let { Base64.encodeToString(it.jpeg, Base64.NO_WRAP) }
                    side = "device"
                    source = answer.source
                    messageKey = "s08.review"
                }
            } finally { busy = false }
        }
    }

    val camera = rememberHoursCamera { photo ->
        if (photo == null) messageKey = "s08.no_model" else read(null, photo)
    }
    ScreenFrame(title = S("s08.title"), onBack = { nav.back() }, task = true) {
        val canRead = gate is GateState.Ready
        ActionButton(text = S("s08.photo"), enabled = !busy, onClick = {
            input = "photo"
            messageKey = if (canRead) null else "s08.no_model"
        })
        ActionButton(text = S("s08.paste"), enabled = !busy, onClick = {
            input = "paste"
            messageKey = if (canRead) null else "s08.no_model"
        })
        ActionButton(text = S("s08.type"), enabled = !busy, onClick = {
            input = "type"
            messageKey = null
        })
        if (input != "type") ReadModelCard(core, gate, onType = { input = "type"; messageKey = null })
        if (canRead && !busy) when (input) {
            "photo" -> {
                ActionButton(text = S("s06.camera"), onClick = camera.capture)
                ActionButton(text = S("s12.file"), onClick = camera.pick)
            }
            "paste" -> {
                HoursField(S("s08.paste_label"), text, { text = it })
                ActionButton(text = S("s08.paste"), enabled = text.isNotBlank(), onClick = { read(text, null) })
            }
        }
        if (busy) WaitCard(S("common.reading"))
        messageKey?.let { if (it == "s08.review") HoursText(S(it)) else ErrorLine(S(it)) }
        if (!busy && settings != null) {
            SourceChip(source)
            for ((index, key) in stubFields.keys.withIndex()) {
                val value = values[key].orEmpty()
                val label = S(stubLabels[index])
                val set: (String) -> Unit = {
                    values = values + (key to it)
                    quotes = quotes - key
                }
                Column {
                    if (key.startsWith("period_")) {
                        HoursDatePicker(label, value, core.today(), set)
                        if (value.isNotEmpty()) QuietButton(text = S("s08.blank"), onClick = { set("") })
                    } else HoursField(label, value, set, KeyboardType.Decimal)
                    quotes[key]?.let {
                        HoursText(S("s08.quote"), small = true)
                        HoursText(displayWords(it), small = true)
                    }
                    StubFieldBlank(side, value)
                }
            }
            ActionButton(text = S("s08.check"), primary = true, onClick = {
                val checked = typedStub(values)
                val stub = core.saveStub(checked, settings, side, rawText, rawPicture)
                if (stub == null) messageKey = "err.save" else nav.replaceTop(Screen.Verdict(stub.word("id").orEmpty()))
            })
        }
    }
}

@Composable
internal fun StubFieldBlank(side: String, value: String) {
    if (side == "device" && value.isBlank()) HoursText(S("s08.blank"), small = true)
}

