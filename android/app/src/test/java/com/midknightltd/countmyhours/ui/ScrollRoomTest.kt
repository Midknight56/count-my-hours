package com.midknightltd.countmyhours.ui

import android.graphics.Bitmap
import android.view.ViewGroup
import androidx.activity.ComponentActivity
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.core.graphics.Insets
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import com.midknightltd.countmyhours.data.hoursReport
import com.midknightltd.countmyhours.data.hoursSettings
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
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.ParameterizedRobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import kotlin.test.assertTrue

/**
 * A 320 x 568 dp phone at a true 200% text size, with its status and navigation bars: every area that scrolls up and down
 * is at least a quarter of the screen high, so its rows can be reached. Checked with the plain header and with the model
 * download bar under it (the tallest top there is).
 */
@RunWith(ParameterizedRobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(qualifiers = "w320dp-h568dp-xxhdpi")
class ScrollRoomTest(private val screen: String, private val state: String) {
    companion object {
        private val names = listOf("tour", "setup", "week", "stubs", "record", "more", "add-shift", "shift", "schedule", "stub-check",
            "verdict", "note", "rules", "model", "ledger", "about", "what-goes-up")

        @JvmStatic
        @ParameterizedRobolectricTestRunner.Parameters(name = "{0} {1}")
        fun cases(): List<Array<Any>> = names.flatMap { n -> listOf("plain", "downloading").map { arrayOf<Any>(n, it) } }
    }

    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() { TestShared.install(); RuntimeEnvironment.setFontScale(2f); LinearFont.on(2f) }
    @After fun tearDown() { LinearFont.off(); scope.cancel() }

    /** The phone's own bars: 24 dp above, 48 dp below (three button navigation). */
    private fun phoneBars() {
        val d = rule.density.density
        rule.runOnUiThread {
            val insets = WindowInsetsCompat.Builder()
                .setInsets(WindowInsetsCompat.Type.statusBars(), Insets.of(0, (24 * d).toInt(), 0, 0))
                .setInsets(WindowInsetsCompat.Type.navigationBars(), Insets.of(0, 0, 0, (48 * d).toInt()))
                .build()
            ViewCompat.dispatchApplyWindowInsets(rule.activity.findViewById<ViewGroup>(android.R.id.content), insets)
        }
        rule.waitForIdle()
    }

    @Test fun everyScrollingAreaHasAQuarterOfTheScreen() {
        val download = state == "downloading"
        val world = DebugWorld(scope, device = FakeDeviceControl(if (download) DeviceStatus.DOWNLOADING else DeviceStatus.UNAVAILABLE),
            world = FakeWorld(deviceAvailable = false, online = false), online = false, today = PunchSeed.DAY)
        if (download) runBlocking { world.core.gate.refresh() }
        val core = world.core
        if (screen == "setup") core.setTourDone(true)
        if (screen != "tour" && screen != "setup") PunchSeed.story(core)
        val shift = core.shiftRecords().firstOrNull()?.shift?.word("id").orEmpty()
        val stub = core.stubRecords().firstOrNull { s -> core.hoursSettings()?.let { core.hoursReport(s, it).gap.state } == "short" }?.word("id").orEmpty()
        val start: Screen? = when (screen) {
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
        rule.setContent { if (start == null) CountMyHoursApp(core) else CountMyHoursApp(core, start) }
        rule.waitForIdle()
        phoneBars()
        if (screen == "note") {
            rule.onNodeWithText(S("s10.write")).performScrollTo().performClick()
            rule.mainClock.advanceTimeBy(3000)
            rule.waitForIdle()
        }
        val d = rule.density.density
        val areas = rule.onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.VerticalScrollAxisRange), useUnmergedTree = true)
            .fetchSemanticsNodes().map { it.boundsInRoot.height / d }
        val bar = rule.onAllNodesWithTag("model-bar", useUnmergedTree = true).fetchSemanticsNodes().size
        File("build/room").mkdirs()
        File("build/room/$screen-$state.txt").writeText("$screen $state bar=$bar areas=${areas.map { it.toInt() }}")
        val picture = rule.onAllNodes(isRoot()).onFirst().captureToImage().asAndroidBitmap()
        File("build/room/$screen-$state.png").outputStream().use { picture.compress(Bitmap.CompressFormat.PNG, 100, it) }
        // For the record: the same screen after one scroll up of its page.
        rule.onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.VerticalScrollAxisRange), useUnmergedTree = true)
            .onFirst().performTouchInput { swipeUp(startY = bottom * 0.95f, endY = top + bottom * 0.05f, durationMillis = 800) }
        rule.waitForIdle()
        val moved = rule.onAllNodes(isRoot()).onFirst().captureToImage().asAndroidBitmap()
        File("build/room/$screen-$state-scrolled.png").outputStream().use { moved.compress(Bitmap.CompressFormat.PNG, 100, it) }
        assertTrue(areas.isNotEmpty(), "$screen: no area that scrolls")
        assertTrue(areas.all { it >= 568f / 4f }, "$screen ($state, download bar $bar): scrolling areas of ${areas.map { it.toInt() }} dp on a 568 dp screen")
    }
}
