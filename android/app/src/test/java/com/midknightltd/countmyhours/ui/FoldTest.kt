package com.midknightltd.countmyhours.ui

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.unit.Density
import com.midknightltd.countmyhours.data.setTourDone
import com.midknightltd.countmyhours.data.shiftRecords
import com.midknightltd.countmyhours.data.stubRecords
import com.midknightltd.countmyhours.debug.DebugWorld
import com.midknightltd.countmyhours.debug.FakeDeviceControl
import com.midknightltd.countmyhours.logic.TestShared
import com.midknightltd.countmyhours.logic.word
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.ParameterizedRobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import kotlin.test.assertTrue

/**
 * Every screen on a 320 x 568 dp phone at a true 200% text size: the page that scrolls keeps at least a third of the
 * screen. A pinned header, footer and tab bar can leave the page almost nothing.
 */
@RunWith(ParameterizedRobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(qualifiers = "w320dp-h568dp-xxhdpi")
class FoldTest(private val name: String) {
    companion object {
        @JvmStatic
        @ParameterizedRobolectricTestRunner.Parameters(name = "{0}")
        fun screens(): List<Array<Any>> = listOf(
            "tour", "setup", "week", "stubs", "record", "more", "add-shift", "shift", "schedule", "stub-check", "verdict", "note",
            "rules", "model", "ledger", "about", "what-goes-up",
        ).map { arrayOf<Any>(it) }
    }

    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() { TestShared.install(); LinearFont.on(2f) }
    @After fun tearDown() { LinearFont.off(); scope.cancel() }

    @Test fun thePageKeepsAThirdOfTheScreen() {
        val world = DebugWorld(scope, device = FakeDeviceControl(DeviceStatus.UNAVAILABLE), world = FakeWorld(deviceAvailable = false, online = false),
            online = false, today = PunchSeed.DAY)
        if (name != "tour" && name != "setup") PunchSeed.story(world.core)
        if (name == "setup") world.core.setTourDone(true)
        val stub = world.core.stubRecords().firstOrNull()?.word("id").orEmpty()
        val shift = world.core.shiftRecords().firstOrNull()?.shift?.word("id").orEmpty()
        val start: Screen? = when (name) {
            "tour", "setup" -> null
            "week" -> Screen.Main(MainTab.Home)
            "stubs" -> Screen.Main(MainTab.Stubs)
            "record" -> Screen.Main(MainTab.Record)
            "more" -> Screen.Main(MainTab.More)
            "add-shift" -> Screen.AddShift
            "shift" -> Screen.Shift(shift)
            "schedule" -> Screen.Schedule
            "stub-check" -> Screen.StubCheck
            "verdict" -> Screen.Verdict(stub)
            "note" -> Screen.Note(stub)
            "rules" -> Screen.Rules
            "model" -> Screen.GateScreen
            "ledger" -> Screen.LedgerScreen
            "about" -> Screen.AboutScreen
            else -> Screen.WhatGoesUpScreen(false)
        }
        rule.setContent {
            val d = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(d.density, 2f)) {
                if (start == null) CountMyHoursApp(world.core) else CountMyHoursApp(world.core, start)
            }
        }
        rule.waitForIdle()
        val density = rule.density.density
        val scrolls = rule.onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.VerticalScrollAxisRange)).fetchSemanticsNodes()
        val page = (scrolls.maxOfOrNull { it.boundsInRoot.height } ?: 0f) / density
        File("build/fold").mkdirs()
        File("build/fold/$name.txt").writeText("$page")
        assertTrue(page >= 568f / 3f, "$name at 200%: the page has $page dp of 568")
    }
}
