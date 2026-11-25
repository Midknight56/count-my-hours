package com.midknightltd.countmyhours.ui

import android.view.ViewGroup
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.size
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.unit.dp
import androidx.core.graphics.Insets
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import com.midknightltd.countmyhours.data.setTourDone
import com.midknightltd.countmyhours.debug.DebugWorld
import com.midknightltd.countmyhours.debug.FakeDeviceControl
import com.midknightltd.countmyhours.logic.TestShared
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
 * A 320 x 568 dp phone with normal text and a keyboard over the lower 42% of the window: on Add shift, Setup and Rules,
 * each text field with focus shows above the keyboard, and the main button of the screen can be brought above it too.
 */
@RunWith(ParameterizedRobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(qualifiers = "w320dp-h568dp-xxhdpi")
class KeyboardRoomTest(private val name: String) {
    companion object {
        @JvmStatic
        @ParameterizedRobolectricTestRunner.Parameters(name = "{0}")
        fun screens(): List<Array<Any>> = listOf("control", "add-shift", "setup", "rules").map { arrayOf<Any>(it) }
    }

    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() = TestShared.install()
    @After fun tearDown() = scope.cancel()

    /** A keyboard as Android reports it: an ime inset over the bottom of the window. Returns the top of the keyboard. */
    private fun keyboard(): Float {
        val high = mainWindow().fetchSemanticsNode().size.height
        val px = (high * 0.42f).toInt()
        rule.runOnUiThread {
            val insets = WindowInsetsCompat.Builder()
                .setInsets(WindowInsetsCompat.Type.ime(), Insets.of(0, 0, 0, px))
                .setVisible(WindowInsetsCompat.Type.ime(), true)
                .build()
            ViewCompat.dispatchApplyWindowInsets(rule.activity.findViewById<ViewGroup>(android.R.id.content), insets)
        }
        rule.waitForIdle()
        return (high - px).toFloat()
    }

    /** The window of the app. A cursor handle in a field adds a second, tiny one. */
    private fun mainWindow() = rule.onAllNodes(isRoot()).onFirst()

    private fun picture(file: String) {
        File("build/keyboard").mkdirs()
        val bmp = mainWindow().captureToImage().asAndroidBitmap()
        File("build/keyboard/$file.png").outputStream().use { bmp.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, it) }
    }

    @Test fun theFocusedFieldAndTheMainButtonStayAboveTheKeyboard() {
        if (name == "control") {
            // The harness itself: a box that keeps its child above the keyboard must see the keyboard.
            rule.setContent { Box(Modifier.fillMaxSize().imePadding()) { Box(Modifier.align(Alignment.BottomCenter).size(10.dp).testTag("probe")) } }
            rule.waitForIdle()
            val top = keyboard()
            val probe = rule.onNodeWithTag("probe").fetchSemanticsNode().boundsInRoot
            assertTrue(probe.bottom <= top + 1f, "the test keyboard reached the layout (probe bottom ${probe.bottom}, keyboard top $top)")
            return
        }
        val world = DebugWorld(scope, device = FakeDeviceControl(DeviceStatus.UNAVAILABLE), world = FakeWorld(deviceAvailable = false, online = false),
            online = false, today = PunchSeed.DAY)
        if (name == "setup") world.core.setTourDone(true) else PunchSeed.story(world.core)
        val button: String
        val start: Screen?
        when (name) {
            "add-shift" -> { start = Screen.AddShift; button = S("s04.save") }
            "setup" -> { start = null; button = S("s02.start") }
            else -> { start = Screen.Rules; button = S("s12.read") }
        }
        rule.setContent { if (start == null) CountMyHoursApp(world.core) else CountMyHoursApp(world.core, start) }
        rule.waitForIdle()
        if (name == "rules") rule.onNodeWithText(S("s12.add")).performScrollTo().performClick()
        rule.waitForIdle()
        val count = rule.onAllNodes(hasSetTextAction()).fetchSemanticsNodes().size
        assertTrue(count > 0, "$name: no text field")
        val bad = mutableListOf<String>()
        val dp = rule.density.density
        for (i in 0 until count) {
            val field = rule.onAllNodes(hasSetTextAction())[i]
            runCatching { field.performScrollTo() }
            field.performClick()
            rule.waitForIdle()
            val top = keyboard()
            // A phone brings the field with focus into view.
            runCatching { field.performScrollTo() }
            rule.waitForIdle()
            val b = field.fetchSemanticsNode().boundsInRoot
            // 24 dp is the smallest a one line field text box can be and still show its words.
            if (b.height / dp < 24f || b.bottom > top + 1f) bad += "field ${i + 1}: shows ${b.height / dp} dp, bottom ${b.bottom / dp} (keyboard top ${top / dp})"
            else println("$name field ${i + 1}: shows ${b.height / dp} dp, bottom ${b.bottom / dp} (keyboard top ${top / dp})")
            if (i == 0) picture(name)
        }
        val top = keyboard()
        val main = rule.onNode(hasText(button) and hasClickAction())
        runCatching { main.performScrollTo() }
        rule.waitForIdle()
        val m = main.fetchSemanticsNode().boundsInRoot
        picture("$name-button")
        if (m.height / dp < 44f || m.bottom > top + 1f) bad += "$button: shows ${m.height / dp} dp, bottom ${m.bottom / dp} (keyboard top ${top / dp})"
        else println("$name $button: shows ${m.height / dp} dp, bottom ${m.bottom / dp} (keyboard top ${top / dp})")
        assertTrue(bad.isEmpty(), "$name:\n" + bad.joinToString("\n"))
    }
}
