package com.midknightltd.countmyhours.logic

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import org.junit.Test
import org.junit.runner.RunWith
import org.junit.runners.Parameterized
import kotlin.test.assertEquals

@RunWith(Parameterized::class)
class ShiftRulesFixtureTest(private val name: String, private val row: JsonObject) {
    companion object {
        @JvmStatic
        @Parameterized.Parameters(name = "{0}")
        fun cases(): List<Array<Any>> = TestShared.fixture("logic/shift_rules.json").rows("cases")
            .map { arrayOf(it.str("name"), it) }
    }

    @Test fun sharedRuleCase() {
        val result = readShiftByRules(row.str("line"), row.str("today"), row.str("zone"))
        assertEquals(row["expected"], result?.let(::JsonArray) ?: JsonNull, name)
    }
}
