package com.midknightltd.countmyhours.ui

import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import com.midknightltd.countmyhours.debug.DebugWorld
import com.midknightltd.countmyhours.logic.TestShared
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import kotlin.test.assertEquals

/**
 * The Ledger has a row for every feature the app registers (another app built its rows from an empty list, so only the
 * model check showed and a cloud answer counted nowhere).
 */
@RunWith(RobolectricTestRunner::class)
@Config(qualifiers = "w393dp-h2400dp")
class LedgerRowsTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() = TestShared.install()
    @After fun tearDown() = scope.cancel()

    @Test fun everyRegisteredFeatureHasItsRow() {
        val world = DebugWorld(scope)
        runBlocking { world.core.start() }
        val registered = world.core.router.featureIds()
        assertEquals(6, registered.size, "registered: $registered")
        rule.setContent { CountMyHoursApp(world.core, Screen.LedgerScreen) }
        rule.waitForIdle()
        for (id in registered) rule.onNodeWithTag("ledger-$id", useUnmergedTree = true).assertExists()
    }
}
