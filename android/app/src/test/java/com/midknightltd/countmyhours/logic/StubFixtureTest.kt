package com.midknightltd.countmyhours.logic

import kotlin.test.*

class StubFixtureTest {
    @Test fun allTwentyStubs() {
        val rows = TestShared.fixture("ai/f3_stubs.json").rows("cases")
        assertEquals(20, rows.size)
        for (row in rows) assertEquals(row["expected"], checkStub(row.obj("answer"), row.str("text")), row.str("name"))
    }

    @Test fun scheduleAndRulesFixtures() {
        for (name in listOf("f2_good", "f2_bad")) {
            val row = TestShared.fixture("ai/$name.json")
            assertEquals(row.rows("expected"), checkSchedule(row.obj("answer")), name)
        }
        for (name in listOf("f4_good", "f4_bad")) {
            val row = TestShared.fixture("ai/$name.json")
            assertEquals(row.rows("expected"), checkRules(row.str("text"), row.obj("answer")), name)
        }
    }
}
