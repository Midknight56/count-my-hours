package com.midknightltd.countmyhours.ui

import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import com.midknightltd.countmyhours.data.*
import com.midknightltd.countmyhours.debug.DebugWorld
import com.midknightltd.countmyhours.debug.FakeDeviceControl
import com.midknightltd.countmyhours.logic.TestShared
import com.midknightltd.countmyhours.logic.checkStub
import com.midknightltd.countmyhours.logic.word
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.hybridkit.guard.DirSchemaSource
import com.midknightltd.hybridkit.guard.SchemaGuard
import java.io.File
import kotlinx.coroutines.*
import kotlinx.serialization.json.*
import org.junit.*
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.assertEquals

@RunWith(RobolectricTestRunner::class)
class DeviceReadSweepScreenTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun install() = TestShared.install()
    @After fun close() = scope.cancel()

    private fun case(id: String) = TestShared.cases(TestShared.fixture("ai/device-read-sweep.json"), "cases")
        .single { it.word("id") == "cmh-$id" }

    private fun raw(row: JsonObject) = row.getValue("raw").jsonArray.first().jsonPrimitive.content

    private fun open(screen: Screen, answer: FakeAnswer): DebugWorld {
        val world = DebugWorld(scope, device = FakeDeviceControl(DeviceStatus.AVAILABLE),
            world = FakeWorld(deviceAvailable = true, online = false), answers = listOf(answer),
            online = false, today = "2026-10-14")
        Seed.workspace(world.core)
        runBlocking { world.core.gate.refresh() }
        rule.setContent { CountMyHoursApp(world.core, screen) }
        return world
    }

    @Test fun stubPasteShowsBlankAndReviewLine() {
        val row = case("stub-03")
        open(Screen.StubCheck, FakeAnswer(STUB_READER, text = raw(row)))
        rule.onNodeWithText(S("s08.paste")).performClick()
        rule.onNodeWithContentDescription(S("s08.paste_label")).performTextInput(row.getValue("args").jsonObject.word("text")!!)
        rule.onAllNodesWithText(S("s08.paste")).onLast().performScrollTo().performClick()
        rule.onNodeWithText(S("s08.review")).assertExists()
        rule.onNodeWithContentDescription(S("s08.gross")).assertTextContains("740", substring = true)
        // Two missing fields and the clear button on the populated end date.
        rule.onAllNodesWithText(S("s08.blank")).assertCountEquals(3)
    }

    @Test fun photoStubWithoutQuotesLeavesFieldsBlank() {
        val row = case("stubphoto-02")
        val guard = SchemaGuard(DirSchemaSource(File(TestShared.dir, "schemas")))
        val result = guard.checkedHoursShape(featureSchema(STUB_READER), raw(row), true, hoursDeviceRepair[STUB_READER])!!
        val fields = checkStub(result.data, device = true)
        assertEquals(JsonNull, fields["gross_cents"])
        rule.setContent { ProvideAppPalette { StubFieldBlank(side = "device", value = "") } }
        rule.onNodeWithText(S("s08.blank")).assertExists()
    }

    @Test fun scheduleNamesTheOmittedDay() {
        val row = case("schedule-06")
        val guard = SchemaGuard(DirSchemaSource(File(TestShared.dir, "schemas")))
        val result = guard.checkedHoursShape(featureSchema(SCHEDULE_READER), raw(row), true)!!
        rule.setContent { ProvideAppPalette { LeftOutRows(result.leftOut, "days", "day") } }
        rule.onNodeWithText("13 Oct was left out.").assertIsDisplayed()
    }

    @Test fun shiftKeepsMidnightAndNamesTheOmittedRow() {
        val row = case("shift-07")
        val raw = raw(row).substringAfter('\n').substringBeforeLast('\n')
        val kept = Json.parseToJsonElement(raw).jsonObject.getValue("shifts").jsonArray
        val dropped = buildJsonObject { put("day_ref", "Saturday"); put("start", "no start") }
        val answer = buildJsonObject { put("shifts", JsonArray(kept + dropped)) }
        open(Screen.AddShift, FakeAnswer(SHIFT_READER, text = answer.toString()))
        rule.onNodeWithContentDescription(S("s04.line")).performTextInput(row.getValue("args").jsonObject.word("line")!!)
        rule.onNodeWithText(S("s04.read")).performScrollTo().performClick()
        rule.onNodeWithText("Saturday was left out.").assertExists()
        rule.onNodeWithText(S("chip.device")).assertExists()
    }
}
