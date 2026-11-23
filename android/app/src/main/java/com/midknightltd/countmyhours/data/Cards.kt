package com.midknightltd.countmyhours.data

import com.midknightltd.countmyhours.logic.*
import com.midknightltd.hybridkit.ai.KitPrompt
import com.midknightltd.hybridkit.core.FailureKind
import com.midknightltd.hybridkit.core.KitFailure
import com.midknightltd.hybridkit.core.Side
import com.midknightltd.hybridkit.queue.HandlerResult
import kotlinx.serialization.json.*
import kotlinx.coroutines.launch

fun Core.ruleCards() = workspace.value.domainRecords
    .filterKeys { it.startsWith("cards/") && it.count { char -> char == '/' } == 1 }.values.toList()

suspend fun Core.queueRulePage(text: String, source: String): String? {
    val name = source.trim().takeIf { it.isNotEmpty() } ?: return null
    val id = workspace.value.record?.id ?: return null
    if (!cloudHelpPasses() || !rulePageAllowed(text, name) || !approveHoursText(RULE_READER, text)) return null
    if (workspace.value.record?.id != id || !cloudHelpPasses() || !rulePageAllowed(text, name)) return null
    val payload = buildJsonObject { put("text", text); put("source", name); put("workspace", id) }
    val jobId = newId()
    val path = hoursPrivateFile("rule-page-$jobId") ?: return null
    if (runCatching { env.store.putFile(path, payload.toString().encodeToByteArray()) }.isFailure) return null
    registerRuleJobs()
    val job = try {
        queue.enqueue(RULE_READER, payloadRef = path, target = jobId, id = jobId, approved = true)
    } catch (cancelled: kotlinx.coroutines.CancellationException) {
        throw cancelled
    } catch (_: Exception) {
        env.store.deleteFile(path)
        return null
    }
    if (online && cloudOpen()) env.scope.launch { queue.runDue(true) }
    return job.id
}

private fun Core.rulePageAllowed(text: String, source: String) =
    text.isNotBlank() && text.length <= 256 * 1024 && privateSources().all { rulesCloudBody(text, it) != null && !containsPrivate(source, it) }

internal fun Core.registerRuleJobs() {
    queue.register(RULE_READER) { job, _ ->
        val path = hoursPrivateFile("rule-page-${job.id}")
        if (path == null || path != job.payloadRef) return@register HandlerResult.Fail("bad_request")
        val body = runCatching {
            Json.parseToJsonElement(env.store.getFile(path)?.decodeToString().orEmpty()).jsonObject
        }.getOrNull()
            ?: return@register HandlerResult.Fail("bad_request")
        val ws = body.word("workspace")
        val text = body.word("text").orEmpty()
        val source = body.word("source").orEmpty()
        if (!job.approved || ws == null || workspace.value.record?.id != ws || !rulePageAllowed(text, source)) {
            return@register HandlerResult.Fail("bad_request")
        }
        if (!cloudOpen() || !online) return@register HandlerResult.Retry(KitFailure(FailureKind.OFFLINE, "Offline"))
        val prompt = KitPrompt(filledPrompt(RULE_READER, mapOf("text" to text)))
        enableHoursCloud(RULE_READER)
        val result = checkedHours(RULE_READER, prompt, Side.CLOUD, { true }) {
            router.text(RULE_READER, it, Side.CLOUD)
        }
        val answer = result.data ?: return@register result.failure?.let { HandlerResult.Retry(it) }
            ?: HandlerResult.Fail("bad_output")
        val cards = checkRules(text, answer)
        val rows = cards.mapIndexed { index, row ->
            val id = "${job.id}-$index"
            "cards/$id" to row.with("id" to JsonPrimitive(id), "source_name" to JsonPrimitive(source))
        }.toMap()
        if (workspace.value.record?.id != ws || !cloudOpen()) return@register HandlerResult.Fail("bad_request")
        val newSources = result.source?.let { side ->
            (rows.keys - workspace.value.domainRecords.keys).associateWith { side }
        }.orEmpty()
        if (rows.isNotEmpty() && !save({ current ->
            if (current.record?.id != ws) null else {
                current.copy(domainRecords = rows + current.domainRecords)
            }
        }, *rows.keys.toTypedArray())) return@register HandlerResult.Fail("write_failed")
        if (newSources.isNotEmpty() && !savePrivate { it.copy(ruleCardSources = it.ruleCardSources + newSources) }) {
            return@register HandlerResult.Fail("write_failed")
        }
        telemetry.log("hours_rules_read", mapOf("source" to "cloud", "cards" to rows.size.coerceAtMost(999),
            "result" to if (rows.isEmpty()) "blocked" else "success"))
        HandlerResult.Done(rows.size.toString())
    }
}
