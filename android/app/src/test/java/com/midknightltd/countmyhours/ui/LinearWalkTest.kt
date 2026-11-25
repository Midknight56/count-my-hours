package com.midknightltd.countmyhours.ui

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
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
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.test.assertEquals

/**
 * Every screen at 320 dp with a true 200% text size (the kit's LinearFont: every size doubles, as on the board and on
 * Android 13; Android 14 and newer grow large text less, and that hid word breaks), with real font measuring (native
 * graphics, a 3x screen; the plain test mode measures text wrongly and reported a break no phone shows): no word is split across two lines
 * and no text is cut. An id of 14 or more characters (a model name) may break anywhere.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(qualifiers = "w320dp-h2400dp-xxhdpi")
class LinearWalkTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() { TestShared.install(); LinearFont.on(2f) }
    @After fun tearDown() { LinearFont.off(); scope.cancel() }

    private fun nodes(n: SemanticsNode): List<SemanticsNode> = listOf(n) + n.children.flatMap { nodes(it) }

    /** Split words and cut text on the screen now showing. */
    private fun problems(): List<String> {
        val out = mutableListOf<String>()
        for (n in nodes(rule.onRoot(useUnmergedTree = true).fetchSemanticsNode())) {
            val results = mutableListOf<TextLayoutResult>()
            n.config.getOrNull(SemanticsActions.GetTextLayoutResult)?.action?.invoke(results)
            for (r in results) {
                val text = r.layoutInput.text.text
                if (r.multiParagraph.didExceedMaxLines || (0 until r.lineCount).any { r.isLineEllipsized(it) }) out += "cut text: \"$text\""
                for (line in 0 until r.lineCount - 1) {
                    val end = r.getLineEnd(line)
                    if (end !in 1 until text.length || !text[end - 1].isLetterOrDigit() || !text[end].isLetterOrDigit()) continue
                    val word = Regex("""\S+""").findAll(text).first { end in it.range }.value
                    if (word.length < 14) out += "word split across lines: \"$text\" (\"$word\")"
                }
            }
        }
        return out.distinct()
    }

    private fun world(seed: Boolean = true) = DebugWorld(scope, device = FakeDeviceControl(DeviceStatus.UNAVAILABLE),
        world = FakeWorld(deviceAvailable = false, online = false), online = false, today = PunchSeed.DAY).also { if (seed) PunchSeed.story(it.core) }

    @Test fun noScreenSplitsAWordOrCutsText() {
        val found = mutableListOf<String>()
        val w = world()
        val stub = w.core.stubRecords().first().word("id").orEmpty()
        val shift = w.core.shiftRecords().first { it.shift.word("date") == "2026-11-09" }.shift.word("id").orEmpty()
        var current by mutableStateOf<Screen>(Screen.Main(MainTab.Home))
        rule.setContent {
            val d = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(d.density, 2f)) { key(current) { CountMyHoursApp(w.core, current) } }
        }
        fun visit(name: String, screen: Screen, after: () -> Unit = {}) {
            current = screen
            rule.waitForIdle()
            after()
            problems().forEach { found += "$name: $it" }
        }
        visit("Week", Screen.Main(MainTab.Home))
        visit("Add shift", Screen.AddShift) {
            rule.onNodeWithContentDescription(S("s04.line")).performTextInput("2026-11-03 09:00 to 18:00")
            rule.onNodeWithText(S("s04.read")).performClick()
            rule.mainClock.advanceTimeBy(2000)
            rule.waitForIdle()
        }
        visit("Verdict", Screen.Verdict(stub))
        visit("Note to payroll", Screen.Note(stub)) {
            rule.onNodeWithText(S("s10.write")).performClick()
            rule.mainClock.advanceTimeBy(2000)
            rule.waitForIdle()
        }
        visit("Stubs", Screen.Main(MainTab.Stubs))
        visit("Record", Screen.Main(MainTab.Record))
        visit("More", Screen.Main(MainTab.More))
        visit("Shift", Screen.Shift(shift))
        visit("Schedule", Screen.Schedule)
        visit("Stub check", Screen.StubCheck)
        visit("Rules", Screen.Rules)
        visit("Model", Screen.GateScreen)
        visit("Ledger", Screen.LedgerScreen)
        visit("About", Screen.AboutScreen)
        visit("What goes up", Screen.WhatGoesUpScreen(false))
        assertEquals(emptyList<String>(), found, "words split or text cut at 320 dp with a true 200% text size")
    }
}
