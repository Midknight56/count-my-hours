package com.midknightltd.countmyhours.ui

import com.midknightltd.countmyhours.logic.TestShared
import org.junit.After
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import java.util.TimeZone
import kotlin.test.assertEquals

/** The live app showed "Entered at: Nov 26, 2:17 AM" at 10:17 PM on Nov 25: the stored stamp is UTC, printed as is. */
@RunWith(RobolectricTestRunner::class)
class StampLabelTest {
    private val was = TimeZone.getDefault()

    @Before fun setUp() = TestShared.install()
    @After fun tearDown() = TimeZone.setDefault(was)

    @Test fun theTimeEnteredIsShownInTheDeviceZone() {
        TimeZone.setDefault(TimeZone.getTimeZone("America/Halifax"))
        assertEquals("Nov 25, 10:17 PM", stampLabel("2026-11-26T02:17:00.000Z"))
        TimeZone.setDefault(TimeZone.getTimeZone("Asia/Tokyo"))
        assertEquals("Nov 26, 11:17 AM", stampLabel("2026-11-26T02:17:00.000Z"))
    }

    @Test fun aStampWithItsOwnOffsetKeepsItsWallTime() {
        TimeZone.setDefault(TimeZone.getTimeZone("Asia/Tokyo"))
        assertEquals("Nov 2, 9:00 AM", stampLabel("2026-11-02T09:00:00-05:00"))
    }
}
