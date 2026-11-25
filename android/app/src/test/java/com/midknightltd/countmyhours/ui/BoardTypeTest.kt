package com.midknightltd.countmyhours.ui

import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp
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
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.time.LocalDate
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * A 390 dp phone at normal text, as the board draws it: times, hours and money in the number face, body size, the text
 * colour; Verdict's week names small; the Write button no wider than its words need; the date box the system's size.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(qualifiers = "w390dp-h2000dp-xxhdpi")
class BoardTypeTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() = TestShared.install()
    @After fun tearDown() = scope.cancel()

    private fun world() = DebugWorld(scope, device = FakeDeviceControl(DeviceStatus.UNAVAILABLE),
        world = FakeWorld(deviceAvailable = false, online = false), online = false, today = PunchSeed.DAY).also { PunchSeed.story(it.core) }

    private fun layout(match: SemanticsMatcher): TextLayoutResult {
        val node = rule.onAllNodes(match, useUnmergedTree = true).onFirst().fetchSemanticsNode()
        val out = mutableListOf<TextLayoutResult>()
        node.config.getOrNull(SemanticsActions.GetTextLayoutResult)?.action?.invoke(out)
        return out.first()
    }

    private data class Drawn(val number: Boolean, val size: Float, val weight: Int, val plain: Boolean)

    /** How the words at [part] of a text are drawn: the span over them, over the text's own style. */
    private fun drawn(of: TextLayoutResult, text: androidx.compose.ui.graphics.Color, part: String? = null): Drawn {
        var style = of.layoutInput.style.toSpanStyle()
        if (part != null) {
            val at = of.layoutInput.text.text.indexOf(part)
            assertTrue(at >= 0, "\"$part\" in \"${of.layoutInput.text.text}\"")
            of.layoutInput.text.spanStyles.filter { it.start <= at && it.end >= at + part.length }.forEach { style = style.merge(it.item) }
        }
        return Drawn(style.fontFamily == Faces.mono, style.fontSize.value, (style.fontWeight ?: FontWeight.Normal).weight, style.color == text)
    }

    @Test fun aShiftsTimesOnWeekAreNumbersInTheTextColour() {
        val world = world()
        rule.setContent { CountMyHoursApp(world.core, Screen.Main(MainTab.Home)) }
        rule.waitForIdle()
        val text = layout(hasText("Nov 9", substring = false)).layoutInput.style.color
        val times = layout(hasText("9:00 AM to 6:00 PM"))
        assertEquals(Drawn(true, 17f, 500, true), drawn(times, text, "9:00 AM to 6:00 PM"))
    }

    @Test fun verdictsWeekLinesAndPayTableAreDrawnAsTheBoardDrawsThem() {
        val world = world()
        val core = world.core
        val stub = core.stubRecords().first { s -> core.hoursSettings()?.let { core.hoursReport(s, it).gap.state } == "short" }.word("id").orEmpty()
        rule.setContent { CountMyHoursApp(core, Screen.Verdict(stub)) }
        rule.waitForIdle()
        val name = layout(hasText("Week of Nov 2"))
        val label = layout(hasText(S("s09.regular")))
        val text = label.layoutInput.style.color
        assertEquals(14.sp to 600, name.layoutInput.style.fontSize to name.layoutInput.style.fontWeight?.weight, "week name")
        val sub = layout(hasText(S("s09.regular") + " 18", substring = true))
        assertEquals(Drawn(true, 17f, 500, true), drawn(sub, text, "18"), "week hours")
        assertEquals(17.sp to 400, label.layoutInput.style.fontSize to (label.layoutInput.style.fontWeight?.weight ?: 400), "table label")
        assertEquals(Drawn(true, 17f, 500, true), drawn(layout(hasText("35.5")), text), "table value")
        assertEquals(Drawn(true, 17f, 600, true), drawn(layout(hasText("$532.50")), text), "money")
    }

    @Test fun theWriteButtonIsAsWideAsItsWordsNeed() {
        val world = world()
        val core = world.core
        val stub = core.stubRecords().first { s -> core.hoursSettings()?.let { core.hoursReport(s, it).gap.state } == "short" }.word("id").orEmpty()
        rule.setContent { CountMyHoursApp(core, Screen.Note(stub)) }
        rule.waitForIdle()
        val wide = rule.onNode(hasText(S("s10.write")) and hasClickAction()).fetchSemanticsNode().boundsInRoot.width / rule.density.density
        assertTrue(wide in 44f..200f, "Write is $wide dp wide on a 390 dp phone")
    }

    @OptIn(ExperimentalMaterial3Api::class)
    @Test @Config(qualifiers = "w390dp-h844dp-xxhdpi")
    fun theDateBoxIsAsHighAsTheSystemsAtNormalText() {
        var ours by mutableStateOf(false)
        rule.setContent {
            ProvideAppPalette {
                if (ours) ThemedDatePicker(LocalDate.of(2026, 11, 9), LocalDate.of(2026, 11, 9), {}, {})
                else DatePickerDialog(onDismissRequest = {}, confirmButton = { TextButton(onClick = {}) { Text("Done") } },
                    dismissButton = { TextButton(onClick = {}) { Text("Cancel") } }) {
                    DatePicker(state = rememberDatePickerState(initialSelectedDateMillis = 1_794_182_400_000), showModeToggle = false)
                }
            }
        }
        fun high(): Float {
            rule.mainClock.advanceTimeBy(1000)
            rule.waitForIdle()
            return org.robolectric.shadows.ShadowDialog.getLatestDialog().window!!.decorView.height / rule.density.density
        }
        val system = high()
        ours = true
        val mine = high()
        assertTrue(kotlin.math.abs(mine - system) <= 1f, "the date box is $mine dp high, the system's is $system dp")
    }
}
