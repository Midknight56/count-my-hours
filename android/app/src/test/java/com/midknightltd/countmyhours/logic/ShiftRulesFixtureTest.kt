package com.midknightltd.countmyhours.logic

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import org.junit.Test
import kotlin.test.assertEquals

class ShiftRulesFixtureTest {
    @Test fun sharedRulesCases() {
        val cases = TestShared.fixture("logic/shift_rules.json").rows("cases")
        for (row in cases) {
            val result = readShiftByRules(row.str("line"), row.str("today"), row.str("zone"))
            assertEquals(row["expected"], result?.let(::JsonArray) ?: JsonNull, row.str("name"))
        }
    }
}
