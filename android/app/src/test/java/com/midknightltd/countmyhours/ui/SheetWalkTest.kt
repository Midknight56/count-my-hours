package com.midknightltd.countmyhours.ui

import android.graphics.Bitmap
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
import com.midknightltd.countmyhours.data.SHIFT_READER
import com.midknightltd.countmyhours.data.answerEligibility
import com.midknightltd.countmyhours.data.setCloudHelp
import com.midknightltd.countmyhours.data.shiftRecords
import com.midknightltd.countmyhours.data.stubRecords
import com.midknightltd.countmyhours.debug.DebugWorld
import com.midknightltd.countmyhours.debug.FakeDeviceControl
import com.midknightltd.countmyhours.logic.TestShared
import com.midknightltd.countmyhours.logic.word
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.hybridkit.preview.Attachment
import com.midknightltd.hybridkit.preview.Decision
import com.midknightltd.hybridkit.preview.Payload
import kotlinx.coroutines.CompletableDeferred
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
import org.robolectric.annotation.GraphicsMode
import java.io.File
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * Every pop-up and sheet on a 320 x 568 dp phone with a true 200% text size: the date and time pickers, the menus, the
 * delete question, the send approval sheet (text, photo, the two questions, help off), the conflict sheet and the cards
 * that open on More. No word splits across two lines, no text is cut, headings included.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(qualifiers = "w320dp-h568dp-xxhdpi")
class SheetWalkTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val found = linkedSetOf<String>()
    private val seen = mutableListOf<String>()

    @Before fun setUp() { TestShared.install(); org.robolectric.RuntimeEnvironment.setFontScale(2f); LinearFont.on(2f) }
    @After fun tearDown() { LinearFont.off(); scope.cancel() }

    private var round by mutableIntStateOf(0)
    private lateinit var world: DebugWorld
    private var screen: Screen? = null

    private fun show() {
        rule.setContent {
            val d = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(d.density, 2f)) {
                key(round) { screen.let { if (it == null) CountMyHoursApp(world.core) else CountMyHoursApp(world.core, it) } }
            }
        }
        rule.waitForIdle()
    }

    private fun open(next: Screen?) {
        screen = next
        // The app keeps its screen history on the core (for a rotation): forget it, so each pass starts on this screen.
        world.core.navHolder = null
        round++
        rule.mainClock.advanceTimeBy(500)
        rule.waitForIdle()
    }

    private fun all(n: SemanticsNode): List<SemanticsNode> = listOf(n) + n.children.flatMap { all(it) }

    private fun windows() = rule.onAllNodes(isRoot(), useUnmergedTree = true).fetchSemanticsNodes()

    /** Split words and cut text in every window now showing. A word with a digit or a mark in it (a model name) may break. */
    private fun check(where: String) {
        seen += where
        File("build/sheets").mkdirs()
        File("build/sheets/states.txt").appendText("$where\n")
        // A date or time picker (the pop-up with Done) draws its fixed boxes smaller; every other text is at 200%.
        val picker = windows().size > 1 && rule.onAllNodesWithText(S("common.done")).fetchSemanticsNodes().isNotEmpty()
        val least = if (picker) 0.99f else 1.99f
        for (n in windows().flatMap { all(it) }) {
            val results = mutableListOf<TextLayoutResult>()
            n.config.getOrNull(SemanticsActions.GetTextLayoutResult)?.action?.invoke(results)
            for (r in results) {
                val text = r.layoutInput.text.text
                if (r.layoutInput.density.fontScale < least) found += "$where: not drawn at 200% (${r.layoutInput.density.fontScale}): \"$text\""
                if (r.multiParagraph.didExceedMaxLines || (0 until r.lineCount).any { r.isLineEllipsized(it) }) found += "$where: cut text: \"$text\""
                if (r.didOverflowHeight) found += "$where: text lower than its box needs: \"$text\""
                for (line in 0 until r.lineCount - 1) {
                    val end = r.getLineEnd(line)
                    if (end !in 1 until text.length || !text[end - 1].isLetterOrDigit() || !text[end].isLetterOrDigit()) continue
                    val word = Regex("""\S+""").findAll(text).first { end in it.range }.value
                    if (word.none { it.isDigit() || it in "._/@" }) found += "$where: word split across lines: \"$text\" (\"$word\")"
                }
            }
        }
    }

    private fun picture(name: String) {
        val file = name.lowercase().replace(Regex("[^a-z0-9]+"), "-").trim('-')
        File("build/sheets").mkdirs()
        // A dialog is its own window: draw that window (a capture of its node gives the screen behind).
        val dialog = org.robolectric.shadows.ShadowDialog.getLatestDialog()?.takeIf { it.isShowing }
        val bmp = if (dialog != null) {
            val decor = dialog.window!!.decorView
            Bitmap.createBitmap(decor.width.coerceAtLeast(1), decor.height.coerceAtLeast(1), Bitmap.Config.ARGB_8888).also { b ->
                rule.runOnUiThread { decor.draw(android.graphics.Canvas(b)) }
            }
        } else rule.onAllNodes(isRoot()).onFirst().captureToImage().asAndroidBitmap()
        File("build/sheets/$file.png").outputStream().use { bmp.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    /** Each button of a pop-up window shows whole inside the window, so it can be pressed. */
    private fun buttonsShow(where: String, vararg words: String) {
        for (w in words) {
            val nodes = rule.onAllNodes(hasText(w) and hasClickAction()).fetchSemanticsNodes()
            val n = nodes.lastOrNull() ?: run { found += "$where: no button \"$w\""; continue }
            val dp = rule.density.density
            val b = n.boundsInRoot
            val rootHigh = windows().last().size.height
            val window = windows().last()
            // The whole button must be inside the phone: a window wider than the screen cuts its right side.
            val right = n.positionOnScreen.x + n.size.width
            if (b.height / dp < 40f || b.width / dp < 40f || b.bottom > rootHigh + 1f || b.width + 1f < n.size.width || right / dp > 320.5f || window.size.width / dp > 320.5f) {
                found += "$where: button \"$w\" shows ${b.width / dp} of ${n.size.width / dp} dp wide, ${b.height / dp} high, right ${right / dp}, window ${window.size.width / dp} (phone 320)"
            }
        }
    }

    /** Opens each control of a screen in turn; when a second window comes up (a menu or a picker), checks it. */
    private fun popups(name: String, at: Screen?, prepare: () -> Unit = {}): Int {
        open(at)
        prepare()
        check(name)
        val controls = hasClickAction() and hasSetTextAction().not() and isEnabled()
        val count = rule.onAllNodes(controls).fetchSemanticsNodes().size
        var opened = 0
        for (i in 0 until count) {
            open(at)
            prepare()
            val node = rule.onAllNodes(controls)
            if (i >= node.fetchSemanticsNodes().size) break
            val n = node[i].fetchSemanticsNode()
            val label = n.config.getOrNull(SemanticsProperties.Text)?.joinToString(" ")
                ?: all(n).firstNotNullOfOrNull { it.config.getOrNull(SemanticsProperties.Text)?.joinToString(" ") } ?: "control $i"
            val before = windows().size
            runCatching { node[i].performScrollTo() }
            runCatching { node[i].performClick() }
            rule.mainClock.advanceTimeBy(1000)
            rule.waitForIdle()
            if (windows().size > before) {
                opened++
                val where = "$name > $label"
                check(where)
                picture(where)
                if (rule.onAllNodesWithText(S("common.done")).fetchSemanticsNodes().isNotEmpty()) buttonsShow(where, S("common.done"), S("common.cancel"))
                if (rule.onAllNodesWithText(S("s05.delete_prompt")).fetchSemanticsNodes().isNotEmpty()) buttonsShow(where, S("s05.delete"), S("s05.keep"))
            }
        }
        return opened
    }

    @Test fun everyPickerMenuAndQuestionKeepsItsWordsWhole() {
        world = DebugWorld(scope, device = FakeDeviceControl(DeviceStatus.UNAVAILABLE),
            world = FakeWorld(deviceAvailable = false, online = false), online = false, today = PunchSeed.DAY)
        screen = null
        show()
        check("Tour 1")
        var card = 1
        while (card < 6 && rule.onAllNodesWithText(S("common.next")).fetchSemanticsNodes().isNotEmpty()) {
            rule.onNodeWithText(S("common.next")).performClick()
            rule.waitForIdle()
            check("Tour ${++card}")
        }
        val counts = linkedMapOf<String, Int>()
        counts["Setup"] = popups("Setup", Screen.Setup)
        PunchSeed.story(world.core)
        val shift = world.core.shiftRecords().first { it.shift.word("date") == "2026-11-09" }.shift.word("id").orEmpty()
        val stub = world.core.stubRecords().first().word("id").orEmpty()
        counts["Add shift"] = popups("Add shift", Screen.AddShift)
        counts["Shift"] = popups("Shift", Screen.Shift(shift))
        val edited = world.core.shiftRecords().first().shift.word("id").orEmpty()
        counts["Shift edit"] = popups("Shift edit", Screen.Shift(edited)) {
            // The screen may still be in edit mode from the pass before: Edit shows only when it is not.
            if (rule.onAllNodesWithText(S("s05.edit")).fetchSemanticsNodes().isNotEmpty()) {
                rule.onNodeWithText(S("s05.edit")).performScrollTo().performClick()
                rule.waitForIdle()
            }
            rule.onNodeWithTag("shift-card", useUnmergedTree = true).assertExists()
        }
        counts["Schedule"] = popups("Schedule", Screen.Schedule)
        counts["Stub check"] = popups("Stub check", Screen.StubCheck)
        open(Screen.Rules)
        rule.onNodeWithText(S("s12.add")).performScrollTo().performClick()
        rule.waitForIdle()
        check("Rules > add a page")
        for (tag in listOf("more-workspace", "more-copy", "more-restore", "more-older", "more-delete")) {
            open(Screen.Main(MainTab.More))
            if (rule.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isEmpty()) continue
            rule.onNodeWithTag(tag, useUnmergedTree = true).performScrollTo().performClick()
            rule.waitForIdle()
            check("More > $tag")
            picture("More $tag")
            if (tag == "more-delete") {
                rule.onNodeWithTag("more-delete-next", useUnmergedTree = true).performScrollTo().performClick()
                rule.waitForIdle()
                check("More > delete step 2")
                picture("More delete step 2")
            }
        }
        open(Screen.WhatGoesUpScreen(true))
        check("What goes up (second form)")
        open(Screen.Verdict(stub))
        check("Verdict")

        // The conflict sheet, over the Week screen.
        open(Screen.Main(MainTab.Home))
        val flow = world.core.javaClass.getDeclaredField("conflictsFlow").apply { isAccessible = true }
        @Suppress("UNCHECKED_CAST")
        val conflicts = flow.get(world.core) as kotlinx.coroutines.flow.MutableStateFlow<Set<String>>
        rule.runOnUiThread { conflicts.value = setOf("workspace") }
        rule.waitForIdle()
        rule.onNodeWithTag("conflict-sheet", useUnmergedTree = true).assertExists()
        check("Conflict sheet")
        picture("Conflict sheet")
        rule.runOnUiThread { conflicts.value = emptySet() }
        rule.waitForIdle()

        // The send approval sheet: offline first, then (a world with a connection) help off, the two questions, text and photo.
        fun sheet(where: String, payload: Payload, mustShow: String) {
            rule.runOnUiThread { world.core.sheetFlow.value = com.midknightltd.countmyhours.data.Core.SheetRequest(payload, CompletableDeferred<Decision>()) }
            rule.waitForIdle()
            rule.onNodeWithTag(mustShow, useUnmergedTree = true).assertExists()
            check(where)
            picture(where)
            rule.runOnUiThread { world.core.sheetFlow.value = null }
            rule.waitForIdle()
        }
        val text = Payload(SHIFT_READER, "Worked 9 to 5:30, half hour lunch")
        sheet("Send sheet, offline", text, "up-sheet")

        // A new world with a connection.
        world = DebugWorld(scope, device = FakeDeviceControl(DeviceStatus.UNAVAILABLE),
            world = FakeWorld(deviceAvailable = false, online = true), online = true, today = PunchSeed.DAY)
        runBlocking { world.core.start() }
        PunchSeed.story(world.core)
        open(Screen.Main(MainTab.Home))
        sheet("Send sheet, help off", text, "up-blocked")
        rule.runOnUiThread { world.core.setCloudHelp(true) }
        rule.waitForIdle()
        sheet("Send sheet, two questions", text, "up-questions")
        rule.runOnUiThread { world.core.answerEligibility(true, "US") }
        rule.waitForIdle()
        sheet("Send sheet, text", text, "up-send")
        sheet("Send sheet, photo", Payload(SHIFT_READER, "Read this pay stub", listOf(Attachment("image", 1_234_567, "pay-stub-photo.jpg"))), "up-tick")

        println("pop-ups opened: $counts")
        println("states checked: ${seen.size}")
        File("build/sheets/states.txt").appendText("$counts\n")
        assertTrue(counts.getValue("Setup") >= 5 && counts.getValue("Shift edit") >= 3, "the walk opened too few pop-ups: $counts")
        assertEquals(emptyList<String>(), found.toList(), "pop-ups at 320 x 568 with a true 200% text size")
    }
}
