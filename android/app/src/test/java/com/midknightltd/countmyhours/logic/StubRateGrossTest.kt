package com.midknightltd.countmyhours.logic

import kotlinx.serialization.json.*
import org.junit.Before
import org.junit.Test
import kotlin.test.assertEquals

class StubRateGrossTest {
    @Before fun setUp() = TestShared.install()

    @Test fun refusesRegularPayReadAsTheRate() {
        val answer = stub("72", "1332", "1443.00")
        for (device in listOf(false, true)) {
            val checked = checkStub(answer, device = device)

            assertEquals(field("4320", "Regular hours 72"), checked["regular_minutes"])
            assertEquals(field("144300", "Gross 1443.00"), checked["gross_cents"])
            assertEquals(JsonNull, checked["rate_cents"])
        }
    }

    @Test fun refusesEvenAFractionOfACentAboveGross() {
        assertEquals(JsonNull, checkStub(stub("0.02", "0.61", "0.01"))["rate_cents"])
    }

    @Test fun keepsRateWhenRegularPayEqualsGross() = assertRateKept("1332.00")

    @Test fun keepsRateWhenGrossAlsoIncludesOvertime() = assertRateKept("1443.00")

    @Test fun keepsRateWithoutGross() = assertRateKept(null)

    @Test fun keepsRateWhenProposedRegularHoursAreRefused() {
        val answer = JsonObject(stub("72", "18.50", "1.00") +
            ("regular_hours" to field("72", "Overtime hours 72")))
        val checked = checkStub(answer, device = true)

        assertEquals(JsonNull, checked["regular_minutes"])
        assertEquals(field("1850", "Rate 18.50"), checked["rate_cents"])
    }

    private fun assertRateKept(gross: String?) {
        assertEquals(field("1850", "Rate 18.50"), checkStub(stub("72", "18.50", gross))["rate_cents"])
    }

    private fun stub(hours: String, rate: String, gross: String?) = buildJsonObject {
        put("regular_hours", field(hours, "Regular hours $hours"))
        put("rate", field(rate, if (rate == "1332") "Regular pay 1332.00" else "Rate $rate"))
        put("gross", gross?.let { field(it, "Gross $it") } ?: JsonNull)
    }

    private fun field(value: String, quote: String) = buildJsonObject {
        put("value", JsonPrimitive(value.toBigDecimal()))
        put("quote", quote)
    }
}
