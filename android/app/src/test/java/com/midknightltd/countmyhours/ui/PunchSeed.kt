package com.midknightltd.countmyhours.ui

import com.midknightltd.countmyhours.data.Core
import com.midknightltd.countmyhours.data.WorkspaceRecord
import com.midknightltd.countmyhours.data.hoursSettings
import com.midknightltd.countmyhours.data.saveShifts
import com.midknightltd.countmyhours.data.saveStub
import com.midknightltd.countmyhours.logic.TestShared
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

/**
 * The 24 Nov 2026 design board's story, for tests and pictures: weeks start on Monday, USD, a two week pay period from
 * Nov 2. Shifts on Nov 2, 3, 9 and 10 (the week of Nov 2 is 18 h, the week of Nov 9 is 17.5 h, 35.5 h in all) and a
 * stub for Nov 2 to Nov 15 that paid 32 h: 3.5 h and $52.50 short. Today is 9 Nov 2026 (give the world today = DAY).
 */
object PunchSeed {
    const val DAY = "2026-11-09"

    private fun shift(date: String, from: String, to: String) = buildJsonObject {
        put("date", date)
        put("start", "${date}T$from:00-05:00")
        put("end", "${date}T$to:00-05:00")
        put("unpaid_break_min", 0)
    }

    fun story(core: Core, withStub: Boolean = true) {
        val fields = JsonObject(TestShared.workspaceFields() + mapOf("week_start" to JsonPrimitive(1), "currency" to JsonPrimitive("USD"), "own_name" to JsonPrimitive("Alex"), "employer_name" to JsonPrimitive("Pier Cafe")))
        assertTrue(core.save({ current ->
            check(current.record == null) { "The punch seed requires an empty store" }
            val time = core.now()
            current.copy(record = WorkspaceRecord(core.newId(), name = "Pier Cafe", createdAt = time, updatedAt = time, domainFields = fields), tourDone = true)
        }, "workspace"))
        assertNotNull(core.saveShifts(listOf(
            shift("2026-11-02", "09:00", "18:00"), shift("2026-11-03", "09:00", "18:00"),
            shift("2026-11-09", "09:00", "18:00"), shift("2026-11-10", "09:00", "17:30"),
        ), "typed"))
        if (withStub) {
            val checked = buildJsonObject {
                for ((key, value) in listOf("period_start" to "2026-11-02", "period_end" to "2026-11-15", "regular_minutes" to "1920",
                    "overtime_minutes" to "0", "rate_cents" to "1500", "gross_cents" to "48000")) put(key, buildJsonObject { put("value", value) })
            }
            assertNotNull(core.saveStub(checked, assertNotNull(core.hoursSettings()), "typed"))
        }
    }
}
