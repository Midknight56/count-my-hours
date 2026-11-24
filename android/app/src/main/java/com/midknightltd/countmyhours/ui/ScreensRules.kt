package com.midknightltd.countmyhours.ui

import android.content.Intent
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.platform.LocalContext
import com.midknightltd.countmyhours.data.*
import com.midknightltd.countmyhours.logic.*
import com.midknightltd.hybridkit.queue.JobStatus
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.JsonObject

@Composable
internal fun RuleSource(source: JsonObject, showQuote: Boolean = false) {
    val context = LocalContext.current
    source.word("source_name")?.let { HoursText(displayWords(it), small = true) }
    val section = source.word("section").orEmpty()
    val url = source.word("url").orEmpty()
    if (section.isNotBlank()) {
        QuietButton(text = displayWords(section), onClick = {
            runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url))) }
        })
    }
    if (showQuote) source.word("quote")?.let { HoursText(displayWords(it), small = true) }
    source.word("read_date")?.let { HoursText(S("s12.read_date", "date" to formatDay(it)), small = true) }
}

@Composable
fun RulesScreen(core: Core, nav: NavState) {
    val workspace by core.workspace.collectAsState()
    val privateData by core.privateData.collectAsState()
    val ws = workspace.record?.id
    val settings = remember(workspace) { core.hoursSettings() }
    val cards = remember(workspace) { core.ruleCards() }
    val jobs by core.env.jobStore.observe().collectAsState(initial = emptyList())
    val online by core.env.signal.online.collectAsState()
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val pack = remember { federalRule() }
    val preset = remember(pack) { OvertimeRule.from(pack) }
    var opened by rememberSaveable(ws) { mutableStateOf(false) }
    var text by remember(ws) { mutableStateOf("") }
    var name by remember(ws) { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    val job = jobs.lastOrNull { ws != null && it.payloadRef?.startsWith("work/hours/$ws/") == true && it.kind == RULE_READER }
    val file = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) {
            busy = true
            scope.launch {
                try {
                    val page = withContext(Dispatchers.IO) {
                        context.contentResolver.openInputStream(uri)?.use { stream ->
                            val bytes = readRuleFile(stream)
                            if (bytes.size > 256 * 1024) null else bytes.decodeToString(throwOnInvalidSequence = true)
                        }
                    }
                    if (page != null) text = page
                    failed = page == null
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (_: Exception) {
                    failed = true
                } finally { busy = false }
            }
        }
    }
    ScreenFrame(title = S("s12.title"), onBack = { nav.back() }, task = true) {
        SectionTitle(S("s12.current"))
        val rule = settings?.rule
        if (rule == preset) {
            HoursText(S("s02.preset"))
            SectionTitle(S("s12.source"))
            RuleSource(pack, showQuote = true)
            pack.objects("additional_sources").forEach { RuleSource(it, showQuote = true) }
        } else if (rule != null) {
            HoursText(S("s02.${rule.kind}"))
            if (rule.kind != "none") {
                HoursText(S("s02.threshold") + "  " + rule.thresholdHours)
                HoursText(S("s02.multiplier") + "  " + rule.multiplier)
            }
        }
        ActionButton(text = S("s12.add"), enabled = !busy, onClick = { opened = !opened })
        if (opened) {
            HoursField(S("s12.source"), name, { name = it })
            HintField(label = S("s12.page"), value = text, onValueChange = { text = it }, placeholder = S("s12.paste"))
            ActionButton(text = S("s12.file"), enabled = !busy, onClick = {
                failed = runCatching { file.launch(arrayOf("text/plain")) }.isFailure
            })
            ActionButton(text = S("s12.read"), primary = true,
                enabled = !busy && ws != null && name.isNotBlank() && text.isNotBlank(), onClick = {
                    val page = text
                    val source = name
                    busy = true
                    failed = false
                    scope.launch {
                        try {
                            failed = core.queueRulePage(page, source) == null
                        } finally { busy = false }
                    }
                })
        }
        when {
            failed -> ErrorLine(S("s12.no_cards"))
            busy || job?.status == JobStatus.RUNNING -> WaitCard(S("common.reading"))
            job?.status in setOf(JobStatus.WAITING, JobStatus.WAITING_QUOTA) -> HoursText(S(if (online) "s12.waiting_cloud" else "s12.queued"))
            job?.status in setOf(JobStatus.BLOCKED, JobStatus.FAILED) || job?.result == "0" -> HoursText(S("s12.no_cards"))
        }
        if (cards.isNotEmpty()) SectionTitle(S("s12.cards"))
        for (card in cards) {
            CardBox {
                Column(verticalArrangement = Arrangement.spacedBy(Tokens.inner)) {
                    HoursText(S("s12.${card.word("topic")}"))
                    SourceChip(privateData.ruleCardSources["cards/${card.word("id")}"])
                    HoursText(displayWords(card.word("quote").orEmpty()))
                    HoursText(displayWords(card.word("source_name").orEmpty()), small = true)
                }
            }
        }
    }
}


private fun readRuleFile(stream: java.io.InputStream): ByteArray {
    val limit = 256 * 1024 + 1
    val data = java.io.ByteArrayOutputStream()
    val buffer = ByteArray(8192)
    while (data.size() < limit) {
        val size = stream.read(buffer, 0, minOf(buffer.size, limit - data.size()))
        if (size < 0) break
        data.write(buffer, 0, size)
    }
    return data.toByteArray()
}
