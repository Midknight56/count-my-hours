package com.midknightltd.countmyhours.logic

import kotlinx.serialization.json.*
import org.junit.Before
import org.junit.Test
import kotlin.test.assertEquals

class StubRateWordsTest {
    @Before fun setUp() = TestShared.install()

    @Test fun refusesRegularHoursAsRate() {
        val bank = TestShared.fixture("phone-bank/stub.json")
        val id = "cmh-stub-05"
        val row = TestShared.cases(bank, "cases").single { it.word("id") == id }
        val reply = row.getValue("replies").jsonArray.first().jsonPrimitive.int
        val raw = bank.getValue("answers").jsonObject.getValue(id).jsonArray[reply].jsonPrimitive.content
        val answer = Json.parseToJsonElement(raw.removePrefix("```json\n").removeSuffix("\n```")).jsonObject
        val changed = JsonObject(answer + ("rate" to rate("72", "Regular 72.00")))
        val source = row.getValue("input").jsonObject.word("text")
        assertEquals(JsonNull, checkStub(changed, source, device = true)["rate_cents"])
        val withoutGross = JsonObject(changed + ("gross" to JsonNull))
        assertEquals(JsonNull, checkStub(withoutGross, source, device = true)["rate_cents"])
    }

    @Test fun checksRateEvidence() {
        assertRate("Regular 32 hrs @ 20.00 = 640.00", "20.00", "20", "2000")
        assertRate("72 regular hours at \$18.50", "\$18.50", "18.5", "1850")
        assertRate("Hrs 7Z rte 18.5O grss 1332", "rte 18.5", "18.5", "1850")
        assertRate("Pay \$18.50/hr", "\$18.50/hr", "18.5", "1850")
        assertRate("Taux 19,00 $", "Taux 19,00 $", "19", "1900")
        assertRate("RATE:   18.50", "18.50", "18.5", "1850")
        assertRate("RATE:    18.50", "18.50", "18.5", null)
        assertRate("Rate\r\n18.50", "18.50", "18.5", null)
        assertRate("Prorate 18.50", "18.50", "18.5", null)
        assertRate("72 regular hours at \$18.50", "hours at \$18.50", "18.5", null)
        assertRate("18.50\nrate 18.50", "18.50", "18.5", "1850")
        assertRate("Regular 18.50 /hr", "Regular 18.50", "18.5", null)
        assertRate(null, "Regular 18.50", "18.5", null)
        assertRate(null, "Tarifa 18.50", "18.5", "1850")
    }

    private fun rate(value: String, quote: String) = buildJsonObject {
        put("value", JsonPrimitive(value.toBigDecimal()))
        put("quote", quote)
    }

    private fun assertRate(source: String?, quote: String, value: String, expected: String?) {
        val checked = checkStub(JsonObject(mapOf("rate" to rate(value, quote))), source, device = true)
        assertEquals(expected, checked.shape("rate_cents")?.word("value"), "$source with quote $quote")
    }
}
