package com.midknightltd.countmyhours.ui

import android.graphics.Bitmap
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.text.TextLayoutResult
import com.midknightltd.countmyhours.data.hoursReport
import com.midknightltd.countmyhours.data.hoursSettings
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
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import kotlin.test.assertTrue

/**
 * A 320 x 568 dp phone at a true 200% text size: everything pinned (the header, a task screen's bottom bar, the tabs in
 * their two rows) shows whole, no button in it is squeezed or has cut words, and the page between keeps a third of the
 * screen.
 */
@RunWith(ParameterizedRobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(qualifiers = "w320dp-h568dp-xxhdpi")
class PinnedBarTest(private val name: String) {
    companion object {
        @JvmStatic
        @ParameterizedRobolectricTestRunner.Parameters(name = "{0}")
        fun screens(): List<Array<Any>> =
            listOf("tour", "week", "stubs", "record", "more", "add-shift", "verdict", "note").map { arrayOf<Any>(it) }
    }

    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() { TestShared.install(); RuntimeEnvironment.setFontScale(2f); LinearFont.on(2f) }
    @After fun tearDown() { LinearFont.off(); scope.cancel() }

    @Test fun pinnedPartsShowWhole() {
        val world = DebugWorld(scope, device = FakeDeviceControl(DeviceStatus.UNAVAILABLE),
            world = FakeWorld(deviceAvailable = false, online = false), online = false, today = PunchSeed.DAY)
        if (name != "tour") PunchSeed.story(world.core)
        val core = world.core
        // A stub whose pay is short or over: the screens that pin a next step.
        val stub = core.stubRecords().firstOrNull { s ->
            core.hoursSettings()?.let { core.hoursReport(s, it)?.gap?.state } in setOf("short", "over")
        }?.word("id").orEmpty()
        if (name == "verdict" || name == "note") assertTrue(stub.isNotEmpty(), "the story has a short or over pay stub")
        val start: Screen? = when (name) {
            "tour" -> null
            "week" -> Screen.Main(MainTab.Home)
            "stubs" -> Screen.Main(MainTab.Stubs)
            "record" -> Screen.Main(MainTab.Record)
            "more" -> Screen.Main(MainTab.More)
            "add-shift" -> Screen.AddShift
            "verdict" -> Screen.Verdict(stub)
            else -> Screen.Note(stub)
        }
        rule.setContent { if (start == null) CountMyHoursApp(core) else CountMyHoursApp(core, start) }
        rule.waitForIdle()
        if (name == "note") {
            rule.onNodeWithText(S("s10.write")).performScrollTo().performClick()
            rule.mainClock.advanceTimeBy(3000)
            rule.waitForIdle()
        }
        val dp = rule.density.density
        File("build/pinned").mkdirs()
        val picture = rule.onAllNodes(isRoot()).onFirst().captureToImage().asAndroidBitmap()
        File("build/pinned/$name.png").outputStream().use { picture.compress(Bitmap.CompressFormat.PNG, 100, it) }
        if (name in setOf("add-shift", "verdict", "note")) rule.onNodeWithTag("bottom-action", useUnmergedTree = true).assertExists()

        val pinned = mutableListOf<SemanticsNode>()
        var page = 0f
        fun walk(n: SemanticsNode) {
            if (n.config.getOrNull(SemanticsProperties.VerticalScrollAxisRange) != null) {
                page = maxOf(page, n.boundsInRoot.height / dp)
                return
            }
            pinned += n
            n.children.forEach { walk(it) }
        }
        walk(rule.onAllNodes(isRoot(), useUnmergedTree = true).onFirst().fetchSemanticsNode())

        val bad = mutableListOf<String>()
        var seen = 0
        for (n in pinned) {
            val results = mutableListOf<TextLayoutResult>()
            n.config.getOrNull(SemanticsActions.GetTextLayoutResult)?.action?.invoke(results)
            val press = n.config.getOrNull(SemanticsActions.OnClick) != null
            if (results.isEmpty() && !press) continue
            seen++
            val label = results.firstOrNull()?.layoutInput?.text?.text
                ?: n.config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString(" ")
                ?: n.config.getOrNull(SemanticsProperties.TestTag) ?: "button"
            val shows = n.boundsInRoot
            if (shows.height + 1f < n.size.height || shows.width + 1f < n.size.width) {
                bad += "\"$label\" shows ${shows.width / dp} x ${shows.height / dp} of ${n.size.width / dp} x ${n.size.height / dp} dp"
            }
            if (press && n.size.height / dp < 44f) bad += "\"$label\" is ${n.size.height / dp} dp high"
            for (r in results) {
                if (r.didOverflowHeight || r.multiParagraph.didExceedMaxLines || (0 until r.lineCount).any { r.isLineEllipsized(it) }) {
                    bad += "\"$label\" has cut words"
                }
            }
        }
        println("$name: page ${page} dp, pinned parts $seen")
        File("build/pinned/$name.txt").writeText("$name page $page pinned $seen\n" + bad.joinToString("\n"))
        assertTrue(page >= 568f / 3f, "$name: the page has $page dp of 568")
        assertTrue(bad.isEmpty(), "$name:\n" + bad.joinToString("\n"))
    }
}
