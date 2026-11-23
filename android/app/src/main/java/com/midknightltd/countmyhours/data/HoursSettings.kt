package com.midknightltd.countmyhours.data

import com.midknightltd.countmyhours.logic.*
import java.util.Currency
import kotlinx.serialization.json.*

data class HoursSettings(
    val rateCents: Int, val currency: String, val periodKind: String, val anchor: String,
    val weekStart: Int, val rule: OvertimeRule, val rounding: Int,
) {
    fun period(date: String) = periodFor(date, periodKind, anchor)

    fun json() = buildJsonObject {
        put("rate", rateCents.toBigDecimal().movePointLeft(2).toPlainString().let { Json.parseToJsonElement(it) })
        put("currency", currency)
        put("period_kind", periodKind)
        put("period_anchor", anchor)
        put("week_start", weekStart)
        put("ot_rule", rule.json())
        put("rounding_min", rounding)
    }
}

fun Core.hoursSettings(): HoursSettings? {
    val fields = workspace.value.record?.domainFields ?: return null
    return HoursSettings(
        units(fields.word("rate"), 100) ?: return null,
        fields.word("currency") ?: return null,
        fields.word("period_kind") ?: return null,
        fields.word("period_anchor") ?: return null,
        fields.integer("week_start") ?: return null,
        OvertimeRule.from(fields.shape("ot_rule") ?: return null),
        fields.integer("rounding_min") ?: return null,
    )
}

fun federalRule(): JsonObject = Shared.element("rules/us-federal.json").jsonArray.first().jsonObject

fun Core.createHoursWorkspace(name: String, settings: HoursSettings, own: String, employer: String): Boolean {
    if (settings.period(today()) == null || runCatching { Currency.getInstance(settings.currency) }.isFailure) return false
    val fields = settings.json().with("own_name" to JsonPrimitive(own.trim()), "employer_name" to JsonPrimitive(employer.trim()))
    if (!createWorkspace(name, fields)) return false
    telemetry.log("hours_setup", mapOf("period_kind" to settings.periodKind, "rule_kind" to settings.rule.kind))
    telemetry.log("hours_rule_change", mapOf("kind" to settings.rule.kind))
    return true
}

internal fun Core.hoursPrivateFile(name: String): String? =
    workspace.value.record?.id?.let { "work/hours/$it/$name" }

fun Core.hoursNames(): Map<String, String> {
    val fields = workspace.value.record?.domainFields ?: return emptyMap()
    val schedule = hoursPrivateFile("schedule-name")?.let(env.store::getFile)?.decodeToString().orEmpty()
    return privateNameFields.associateWith { key ->
        if (key == "name_on_schedule") schedule else fields.word(key).orEmpty()
    }
}

internal fun Core.privateSources(): List<Map<String, String>> {
    val private = Shared.element("tables/device_only.json").jsonArray.map { it.jsonPrimitive.content }.toSet()
    return listOf(hoursNames()) + workspace.value.domainRecords.values.map { row ->
        row.filterKeys { it in private }.mapNotNull { (key, _) -> row.word(key)?.let { key to it } }.toMap()
    }
}
