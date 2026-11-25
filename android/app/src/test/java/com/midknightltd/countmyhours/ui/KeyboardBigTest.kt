package com.midknightltd.countmyhours.ui

import android.graphics.Bitmap
import android.view.ViewGroup
import androidx.activity.ComponentActivity
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.core.graphics.Insets
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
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
 * A 320 x 568 dp phone at a true 200% text size, with its status and navigation bars, the keyboard up (260 dp from the
 * bottom) and, where the screen still works while the model downloads, the download bar. On every screen with a text
 * field: each field with focus shows whole above the keyboard, a pinned bar's buttons show whole with it, and the main
 * button can be brought whole above the keyboard.
 */
@RunWith(ParameterizedRobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(qualifiers = "w320dp-h568dp-xxhdpi")
class KeyboardBigTest(private val name: String) {
    companion object {
        @JvmStatic
        @ParameterizedRobolectricTestRunner.Parameters(name = "{0}")
        fun screens(): List<Array<Any>> = listOf("add-shift", "shift-edit", "setup", "rules", "schedule", "stub-paste", "stub-type",
            "note", "note-edit", "workspace", "delete-typed").map { arrayOf<Any>(it) }
    }

    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() { TestShared.install(); RuntimeEnvironment.setFontScale(2f); LinearFont.on(2f) }
    @After fun tearDown() { LinearFont.off(); scope.cancel() }

    private val keyboardTop = 568f - 260f

    /** The phone's bars and the keyboard, as Android reports them (the keyboard covers the navigation bar). */
    private fun insets(keyboard: Boolean) {
        val d = rule.density.density
        rule.runOnUiThread {
            val b = WindowInsetsCompat.Builder()
                .setInsets(WindowInsetsCompat.Type.statusBars(), Insets.of(0, (24 * d).toInt(), 0, 0))
                .setInsets(WindowInsetsCompat.Type.navigationBars(), Insets.of(0, 0, 0, (48 * d).toInt()))
                .setInsets(WindowInsetsCompat.Type.ime(), Insets.of(0, 0, 0, if (keyboard) (260 * d).toInt() else 0))
                .setVisible(WindowInsetsCompat.Type.ime(), keyboard)
                .build()
            ViewCompat.dispatchApplyWindowInsets(rule.activity.findViewById<ViewGroup>(android.R.id.content), b)
        }
        rule.waitForIdle()
    }

    private fun window() = rule.onAllNodes(isRoot()).onFirst()

    /** Why an element does not show whole between the status bar and the keyboard; null when it does. */
    private fun hidden(n: SemanticsNode): String? {
        val d = rule.density.density
        val b = n.boundsInRoot
        // A text box taller than the room over the keyboard (a long note) cannot show whole: a quarter of the screen of it.
        val tall = n.size.height / d > keyboardTop - 24f
        val whole = (if (tall) b.height / d >= 568f / 4f else b.height + 1f >= n.size.height) && b.width + 1f >= n.size.width
        return if (whole && b.top / d >= 23.5f && b.bottom / d <= keyboardTop + 0.5f) null
        else "shows ${(b.height / d).toInt()} of ${(n.size.height / d).toInt()} dp, from ${(b.top / d).toInt()} to ${(b.bottom / d).toInt()} (keyboard at ${keyboardTop.toInt()})"
    }

    private fun label(n: SemanticsNode) = n.config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString(" ")
        ?: n.config.getOrNull(SemanticsProperties.Text)?.joinToString(" ") ?: "field"

    private fun click(text: String) {
        rule.onNode(hasText(text) and hasClickAction()).performScrollTo().performClick()
        rule.waitForIdle()
    }

    @Test fun fieldsAndButtonsShowAboveTheKeyboard() {
        val ready = name == "schedule" || name == "stub-paste"
        val status = when { ready -> DeviceStatus.AVAILABLE; else -> DeviceStatus.DOWNLOADING }
        val world = DebugWorld(scope, device = FakeDeviceControl(status), world = FakeWorld(deviceAvailable = ready, online = false),
            online = false, today = PunchSeed.DAY)
        val core = world.core
        runBlocking { core.gate.refresh() }
        if (name == "setup") core.setTourDone(true) else PunchSeed.story(core)
        val shift = core.shiftRecords().firstOrNull()?.shift?.word("id").orEmpty()
        val stub = core.stubRecords().firstOrNull()?.word("id").orEmpty()
        val start: Screen? = when (name) {
            "add-shift" -> Screen.AddShift
            "shift-edit" -> Screen.Shift(shift)
            "setup" -> null
            "rules" -> Screen.Rules
            "schedule" -> Screen.Schedule
            "stub-paste", "stub-type" -> Screen.StubCheck
            "note", "note-edit" -> Screen.Note(stub)
            else -> Screen.Main(MainTab.More)
        }
        rule.setContent { if (start == null) CountMyHoursApp(core) else CountMyHoursApp(core, start) }
        rule.waitForIdle()
        insets(false)
        val main: SemanticsMatcher
        fun button(key: String) = hasText(S(key)) and hasClickAction()
        when (name) {
            "add-shift" -> main = button("s04.save")
            "shift-edit" -> { click(S("s05.edit")); main = button("s05.save") }
            "setup" -> main = button("s02.start")
            "rules" -> { click(S("s12.add")); main = button("s12.read") }
            "schedule" -> main = button("s06.read")
            "stub-paste" -> { click(S("s08.paste")); main = button("s08.paste") }
            "stub-type" -> { click(S("s08.type")); main = button("s08.check") }
            "note", "note-edit" -> {
                click(S("s10.write"))
                rule.mainClock.advanceTimeBy(3000)
                rule.waitForIdle()
                if (name == "note-edit") { click(S("s10.edit")); main = button("common.done") } else main = button("s10.share")
            }
            "workspace" -> {
                rule.onNodeWithTag("more-workspace", useUnmergedTree = true).performScrollTo().performClick()
                rule.waitForIdle()
                main = button("common.save")
            }
            else -> {
                rule.onNodeWithTag("more-delete", useUnmergedTree = true).performScrollTo().performClick()
                rule.waitForIdle()
                rule.onNodeWithTag("more-delete-next", useUnmergedTree = true).performScrollTo().performClick()
                rule.waitForIdle()
                main = hasTestTag("more-delete-go")
            }
        }
        val all = rule.onAllNodes(hasSetTextAction())
        val count = all.fetchSemanticsNodes().size
        assertTrue(count > 0, "$name: no text field")
        val bad = mutableListOf<String>()
        for (i in 0 until count) {
            insets(false)
            val field = rule.onAllNodes(hasSetTextAction())[i]
            runCatching { field.performScrollTo() }
            field.performClick()
            rule.waitForIdle()
            insets(true)
            // A phone brings the field with focus into view.
            runCatching { field.performScrollTo() }
            rule.waitForIdle()
            val n = field.fetchSemanticsNode()
            hidden(n)?.let { bad += "field ${i + 1} \"${label(n)}\" $it" }
            // A bar that is pinned (not a part of the page that scrolls) shows whole with the field.
            val scrolls = SemanticsMatcher.keyIsDefined(SemanticsProperties.VerticalScrollAxisRange)
            for (pinned in rule.onAllNodes(hasClickAction() and hasAnyAncestor(hasTestTag("bottom-action")) and !hasAnyAncestor(scrolls)).fetchSemanticsNodes()) {
                hidden(pinned)?.let { bad += "with field ${i + 1}: pinned \"${label(pinned)}\" $it" }
            }
            if (i == 0) {
                File("build/keyboard-big").mkdirs()
                val bmp = window().captureToImage().asAndroidBitmap()
                File("build/keyboard-big/$name.png").outputStream().use { bmp.compress(Bitmap.CompressFormat.PNG, 100, it) }
            }
        }
        // The page over the keyboard keeps a quarter of the screen.
        insets(true)
        val pages = rule.onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.VerticalScrollAxisRange), useUnmergedTree = true)
            .fetchSemanticsNodes().map { it.boundsInRoot.height / rule.density.density }
        if (pages.any { it < 568f / 4f }) bad += "the page over the keyboard is ${pages.map { it.toInt() }} dp of 568"
        val last = rule.onAllNodes(main).onLast()
        runCatching { last.performScrollTo() }
        rule.waitForIdle()
        hidden(last.fetchSemanticsNode())?.let { bad += "main button $it" }
        val bmp = window().captureToImage().asAndroidBitmap()
        File("build/keyboard-big/$name-button.png").outputStream().use { bmp.compress(Bitmap.CompressFormat.PNG, 100, it) }
        File("build/keyboard-big/$name.txt").writeText("$name fields $count\n" + bad.joinToString("\n"))
        assertTrue(bad.isEmpty(), "$name:\n" + bad.joinToString("\n"))
    }
}
