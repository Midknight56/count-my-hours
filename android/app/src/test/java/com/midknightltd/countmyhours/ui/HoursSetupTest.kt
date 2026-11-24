package com.midknightltd.countmyhours.ui

import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.printToString
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import com.midknightltd.countmyhours.data.hoursSettings
import com.midknightltd.countmyhours.debug.DebugWorld
import com.midknightltd.countmyhours.logic.TestShared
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
import kotlin.test.assertEquals

@RunWith(RobolectricTestRunner::class)
class HoursSetupTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun resources() = TestShared.install()
    @After fun close() = scope.cancel()

    @Test fun setupRequiresPayRateAndOpensWeekAfterOneSave() {
        val world = DebugWorld(scope, online = false)
        rule.setContent { CountMyHoursApp(world.core) }
        rule.onNodeWithText(S("common.skip")).performClick()
        rule.onNodeWithContentDescription(S("setup.name")).performTextInput("My shifts")
        rule.onNodeWithText(S("s02.start")).performScrollTo().performClick()
        rule.onNodeWithText(S("s02.invalid")).assertExists()
        rule.onNodeWithContentDescription(S("s02.rate")).performScrollTo().performTextInput("15.75")
        rule.onNodeWithText(S("s02.start")).performScrollTo().performClick()
        rule.onNodeWithTag("home-screen").assertExists()
        // The title and the Week tab both say Week.
        rule.onAllNodesWithText(S("s03.title"))[0].assertExists()
        assertEquals("My shifts", world.core.workspace.value.record?.name)
        assertEquals(1575, world.core.hoursSettings()?.rateCents)
        rule.onNodeWithText(S("s03.add_shift")).performScrollTo().performClick()
        // Save is pinned at the bottom of the screen: no scrolling to it.
        rule.onNodeWithText(S("s04.save")).performClick()
        rule.onNodeWithText(S("s04.bad_shift")).assertExists()
        rule.onNodeWithText(S("common.back")).performClick()
        rule.onNodeWithTag("home-screen").assertExists()
    }
}
