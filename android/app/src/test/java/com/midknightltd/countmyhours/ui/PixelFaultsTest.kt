package com.midknightltd.countmyhours.ui

import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import com.midknightltd.countmyhours.data.shiftRecords
import com.midknightltd.countmyhours.debug.DebugWorld
import com.midknightltd.countmyhours.logic.TestShared
import com.midknightltd.countmyhours.logic.word
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import kotlin.test.assertEquals

/**
 * Two faults seen on a real Pixel (24 Nov 2026). The unpaid break box started "0" with the caret before it, so typing
 * 30 gave 300. Start on the setup screen was off with no word on why.
 */
@RunWith(RobolectricTestRunner::class)
@Config(qualifiers = "w393dp-h1600dp")
class PixelFaultsTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun install() = TestShared.install()
    @After fun close() = scope.cancel()

    @Test fun typingInTheBreakBoxReplacesTheZero() {
        val world = DebugWorld(scope, online = false, today = PunchSeed.DAY)
        PunchSeed.story(world.core)
        val shift = world.core.shiftRecords().first().shift.word("id").orEmpty()
        rule.setContent { CountMyHoursApp(world.core, Screen.Shift(shift)) }
        rule.onNodeWithText(S("s05.edit")).performScrollTo().performClick()
        rule.waitForIdle()
        val box = rule.onNode(hasSetTextAction() and hasContentDescription(S("s05.break")))
        box.performScrollTo().performClick()
        rule.waitForIdle()
        box.performTextInput("30")
        rule.waitForIdle()
        assertEquals("30", box.fetchSemanticsNode().config.getOrNull(SemanticsProperties.EditableText)?.text)
    }

    @Test fun setupSaysWhyStartIsOff() {
        val world = DebugWorld(scope, online = false)
        rule.setContent { CountMyHoursApp(world.core) }
        rule.onNodeWithText(S("common.skip")).performClick()
        rule.onNodeWithText(S("setup.name_required")).assertExists()
        val name = rule.onNodeWithContentDescription(S("setup.name"))
        name.performScrollTo().performTextInput("My shifts")
        rule.onAllNodesWithText(S("setup.name_required")).assertCountEquals(0)
        rule.onNodeWithText(S("s02.start")).performScrollTo().assertIsEnabled()
        name.performScrollTo().performTextReplacement("x".repeat(61))
        rule.onNodeWithText(S("setup.name_too_long")).assertExists()
    }
}
