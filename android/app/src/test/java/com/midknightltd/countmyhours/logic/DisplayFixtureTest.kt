package com.midknightltd.countmyhours.logic

import kotlin.test.*

class DisplayFixtureTest {
    @BeforeTest fun resources() = TestShared.install()

    @Test fun day() = assertEquals("Nov 9", formatDay("2026-11-09"))
    @Test fun range() = assertEquals("Nov 2 to Nov 15", formatDateRange("2026-11-02", "2026-11-15"))
    @Test fun years() = assertEquals("Dec 28, 2026 to Jan 10, 2027", formatDateRange("2026-12-28", "2027-01-10"))
    @Test fun sameDay() = assertEquals("Nov 9", formatDateRange("2026-11-09", "2026-11-09"))
    @Test fun timeRange() = assertEquals("9:00 AM to 5:30 PM", formatTimeRange("2026-11-09T09:00:00-05:00", "2026-11-09T17:30:00-05:00"))

    @Test fun noonMidnightAndOvernight() {
        assertEquals("12:00 PM", formatTime("2026-11-09T12:00:00-05:00"))
        assertEquals("12:15 AM", formatTime("2026-11-10T00:15:00-05:00"))
        assertEquals("10:00 PM to 6:00 AM", formatTimeRange("2026-11-09T22:00:00-05:00", "2026-11-10T06:00:00-05:00"))
    }

    @Test fun clockChange() {
        for (offset in listOf("-04:00", "-05:00")) assertEquals("1:30 AM", formatTime("2026-11-01T01:30:00$offset"))
    }

    @Test fun week() = assertEquals("Week of Nov 9", formatWeekOf("2026-11-09"))

    @Test fun avoidsRawDatesAndDashes() {
        for (line in listOf(formatDateRange("2026-11-02", "2026-11-15"),
            formatTimeRange("2026-11-09T09:00:00-05:00", "2026-11-09T17:30:00-05:00"), formatWeekOf("2026-11-09"))) {
            assertFalse(Regex("[‐-―\\-  ]|\\d{4}-\\d{2}-\\d{2}").containsMatchIn(line))
        }
    }

    @Test fun nameHint() = assertEquals("My job", Shared.json("tables/strings.domain.en.json").str("workspace_name_hint"))
}
