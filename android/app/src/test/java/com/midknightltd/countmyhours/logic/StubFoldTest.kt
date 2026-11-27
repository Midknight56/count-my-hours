package com.midknightltd.countmyhours.logic

import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import org.junit.Before
import org.junit.Test
import kotlin.test.assertEquals

class StubFoldTest {
    @Before fun setUp() = TestShared.install()

    private fun field(value: JsonPrimitive, quote: String) = buildJsonObject {
        put("value", value)
        put("quote", quote)
    }

    private fun field(value: Number, quote: String) = field(JsonPrimitive(value), quote)
    private fun field(value: String, quote: String) = field(JsonPrimitive(value), quote)

    private fun check(source: String, vararg fields: Pair<String, JsonObject>) =
        checkStub(JsonObject(mapOf(*fields)), source, device = true)

    @Test fun keepsSourceSpellingAndReadsDecimalCommas() {
        val source = "From 01.10.2026 to 14.10.2026, regular hours: 72, hourly rate: 18,50, gross pay: 1332,00"
        val checked = check(source,
            "period_start" to field("01.10.2026", "Pay Period Start 01.10.2026"),
            "regular_hours" to field(72, "Regular Hours 72"),
            "rate" to field(18.5, "Hourly Rate 18,50"),
            "gross" to field(1332, "Gross Pay 1332,00"))
        assertEquals(JsonNull, checked["period_start"])
        assertEquals(field(4320, "regular hours: 72"), checked["regular_minutes"])
        assertEquals(field(1850, "hourly rate: 18,50"), checked["rate_cents"])
        assertEquals(field(133200, "gross pay: 1332,00"), checked["gross_cents"])
    }

    @Test fun findsRatesGrossWagesAndDatesWithLabelColons() {
        val source = "Hourly Rate: 21.00\nHours Worked: 37.5\nGross Wages: 787.50\n" +
            "Period Start: 2026-10-05\nPeriod End: 2026-10-11"
        val checked = check(source,
            "rate" to field(21, "Hourly Rate 21.00"),
            "gross" to field(787.5, "Gross Wages 787.50"),
            "period_start" to field("2026-10-05", "Period Start 2026-10-05"),
            "period_end" to field("2026-10-11", "Period End 2026-10-11"))
        assertEquals(field(2100, "Hourly Rate: 21.00"), checked["rate_cents"])
        assertEquals(field(78750, "Gross Wages: 787.50"), checked["gross_cents"])
        assertEquals(field("2026-10-05", "Period Start: 2026-10-05"), checked["period_start"])
        assertEquals(field("2026-10-11", "Period End: 2026-10-11"), checked["period_end"])
    }

    @Test fun keepsTableSpacingAndThousandsButRejectsDroppedMultiplier() {
        val source = "Regular       72.00     1,332.00\nOvertime 1.5x  4.00       111.00\n" +
            "Gross pay               1,443.00\nOct 1, 2026 - Oct 14, 2026"
        val checked = check(source,
            "regular_hours" to field(72, "Regular 72.00"),
            "overtime_hours" to field(4, "Overtime 4.00"),
            "gross" to field(1443, "Gross pay 1,443.00"))
        assertEquals(field(4320, "Regular       72.00"), checked["regular_minutes"])
        assertEquals(JsonNull, checked["overtime_minutes"])
        assertEquals(field(144300, "Gross pay               1,443.00"), checked["gross_cents"])
    }

    @Test fun readsFrenchAmountsBeforeTheCurrencySymbol() {
        val checked = check("Heures normales 35 Taux 19,00 \$ Brut 665,00 \$",
            "rate" to field(19, "Taux 19,00"),
            "gross" to field(665, "Brut 665,00"))
        assertEquals(field(1900, "Taux 19,00"), checked["rate_cents"])
        assertEquals(field(66500, "Brut 665,00"), checked["gross_cents"])
    }

    @Test fun stillReadsAThreeDigitGroupAsThousands() {
        val quote = "Gross 1,332"
        assertEquals(field(133200, quote), check(quote, "gross" to field(1332, quote))["gross_cents"])
    }

    @Test fun matchesAColonToSourceTabsAndChecksTheSourceRateContext() {
        val rate = "rate" to field(21, "Hourly Rate: 21.00")
        val quote = "hourly\t rate\t\t21.00"
        assertEquals(field(2100, quote), check(quote, rate)["rate_cents"])
        assertEquals(JsonNull, check("Overtime " + quote, rate)["rate_cents"])
    }

    @Test fun rejectsChangesBeyondTheAllowedFolds() {
        val rate = "rate" to field(21, "Hourly Rate 21.00")
        for (source in listOf("Hourly Rate\n21.00", "Hourly Rate = 21.00", "Rate Hourly 21.00")) {
            assertEquals(JsonNull, check(source, rate)["rate_cents"], source)
        }
    }

    @Test fun rejectsUnsupportedCommaFormats() {
        for (amount in listOf("1.332,00", "1,332,00", "1332,0000", "1332,0")) {
            val quote = "Gross " + amount
            assertEquals(JsonNull, check(quote, "gross" to field(1332, quote))["gross_cents"], amount)
        }
    }
}
