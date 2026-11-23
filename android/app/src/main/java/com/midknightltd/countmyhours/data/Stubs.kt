package com.midknightltd.countmyhours.data

import com.midknightltd.countmyhours.logic.*
import kotlinx.serialization.json.*

fun Core.stubRecords(): List<JsonObject> =
    workspace.value.domainRecords.filterKeys { it.startsWith("stubs/") && it.count { char -> char == '/' } == 1 }
        .values.sortedByDescending { it.word("at") }

fun Core.saveStub(
    checked: JsonObject, settings: HoursSettings, side: String, stubText: String? = null,
    stubPicture: String? = null, zone: String? = null,
): JsonObject? {
    val id = newId()
    val row = buildJsonObject {
        put("id", id)
        for ((name, key) in stubFields) {
            val value = checked.shape(key)?.word("value")
            if (name.startsWith("period_")) put(name, value)
            else {
                val scale = if (name.endsWith("_hours")) 60.0 else 100.0
                put(name, value?.toIntOrNull()?.div(scale))
            }
        }
        put("quotes", JsonObject(emptyMap()))
        put("side", side)
        put("at", now())
        if (!stubText.isNullOrBlank()) put("stub_text", stubText)
        if (!stubPicture.isNullOrBlank()) put("stub_picture", stubPicture)
    }
    val gap = hoursReport(row, settings, zone).gap
    val stub = row.with("verdict" to buildJsonObject {
        put("logged_hours", gap.loggedMinutes / 60.0)
        put("paid_hours", gap.paidMinutes?.div(60.0))
        put("gap_hours", gap.gapMinutes?.div(60.0))
        put("expected_gross", gap.expectedGrossCents / 100.0)
        put("gap_money", gap.gapMoneyCents?.div(100.0))
        put("state", gap.state)
    })
    if (!recordDomainChange("stubs/$id", stub)) return null
    telemetry.log("stub_check", mapOf("state" to gap.state))
    return stub
}
