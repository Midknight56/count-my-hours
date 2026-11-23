package com.midknightltd.countmyhours.ui

import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import com.midknightltd.countmyhours.data.*
import com.midknightltd.countmyhours.logic.*
import com.midknightltd.hybridkit.core.Mode
import com.midknightltd.hybridkit.fake.FakeAnswer
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.*
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.ErrorCollector
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@RunWith(RobolectricTestRunner::class)
class JudgeWalkTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    @get:Rule val sourceLabels = ErrorCollector()

    @Before fun install() = TestShared.install()
    @After fun close() = scope.cancel()

    private fun see(text: String) = rule.onNodeWithText(text).assertExists()
    private fun tap(text: String, scroll: Boolean = true) {
        val node = rule.onNodeWithText(text)
        if (scroll) node.performScrollTo()
        node.performClick()
    }
    private fun type(label: String, value: String) =
        rule.onNodeWithContentDescription(label).performScrollTo().performTextInput(value)
    private fun waitForPreview() {
        val sheet = rule.onAllNodesWithTag("up-sheet")
        rule.waitUntil(5000) {
            sheet.fetchSemanticsNodes().isNotEmpty() ||
                rule.onAllNodesWithText("No rules found on this page.").fetchSemanticsNodes().isNotEmpty()
        }
        assertTrue(sheet.fetchSemanticsNodes().isNotEmpty(), rule.onRoot().printToString())
        see("WHAT GOES UP")
    }

    private fun chip(step: String, text: String) {
        if (rule.onAllNodesWithText(text).fetchSemanticsNodes().isEmpty()) {
            sourceLabels.addError(AssertionError("$step is missing $text"))
        }
    }

    @Test fun judgeCanReadOfflineThenReadRulesAndWriteNoteOnline() {
        val world = walkWorld(scope, true)
        val core = world.core
        val rulePage = TestShared.fixture("ai/f4_good.json")
        val stubFixture = TestShared.fixture("ai/f3_stubs.json").rows("cases").first()
        val stubText = stubFixture.str("text").replace("2026-03-01", "2026-11-02").replace("2026-03-14", "2026-11-15")
        val stubAnswer = Json.parseToJsonElement(stubFixture.obj("answer").toString()
            .replace("2026-03-01", "2026-11-02").replace("2026-03-14", "2026-11-15")).jsonObject
        world.engine.script(
            FakeAnswer(STUB_READER, match = stubText, obj = stubAnswer),
            FakeAnswer(RULE_READER, match = rulePage.str("text"), obj = rulePage.obj("answer")),
            FakeAnswer(PAYROLL_NOTE, obj = builtinNote()),
        )
        rule.setContent { CountMyHoursApp(core) }

        see("Your hours, kept by you.")
        tap("Next", scroll = false)
        see("Check your pay stub.")
        tap("Next", scroll = false)
        see("Works with no signal.")
        tap("Start", scroll = false)

        see("Set up your hours")
        type("Workspace name", "My job")
        type("Pay rate", "15")
        tap("Weekly")
        tap("Every 2 weeks", scroll = false)
        type("Your name", "Alex")
        type("Employer name", "Payroll")
        tap("Start")
        see("Week")

        rule.runOnIdle { world.setOnline(false) }
        see("Offline")
        val shifts = listOf("02" to "17:30", "03" to "18:00", "09" to "18:00", "10" to "18:00")
        for ((day, end) in shifts) {
            val date = "2026-11-$day"
            val line = "$date 09:00 to $end"
            world.engine.script(FakeAnswer(SHIFT_READER, match = line, obj = walkShift(date, end)))
            tap("Add a shift")
            type("Type a line about your shift", line)
            tap("Read shift")
            see(if (end == "17:30") "5:30 PM" else "6:00 PM")
            chip("Read shift on Nov $day", "On this device")
            tap("Save")
            see("Week")
        }
        assertEquals(4, core.shiftRecords().size)

        tap("Check a pay stub")
        tap("Paste")
        type("Paste your pay stub", stubText)
        rule.onAllNodesWithText("Paste").onLast().performScrollTo().performClick()
        see("Check these fields against your stub.")
        chip("Read pay stub", "On this device")
        tap("Check pay stub")
        see("Paid 32 h. You logged 35.5 h. \$52.50 short.")
        rule.onNodeWithTag("up-sheet").assertDoesNotExist()
        assertTrue(world.engine.calls.none { it.spec.mode.canUseCloud })
        rule.runOnIdle { world.setOnline(true) }

        tap("More", scroll = false)
        rule.onNodeWithText("Cloud help").performScrollTo().performClick()
        rule.onNodeWithTag("more-cloud-continue").performScrollTo().performClick()
        tap("Yes")
        rule.onNodeWithTag("country-US").performScrollTo().performClick()
        tap("Continue")
        assertTrue(core.online && core.cloudOpen())
        tap("Home", scroll = false)

        tap("Rules")
        tap("Add an official page")
        type("Source", "Example source")
        type("Page text", rulePage.str("text"))
        tap("Read page")
        waitForPreview()
        see(rulePage.str("text"))
        rule.onNodeWithTag("up-send").performScrollTo().performClick()
        runCatching { rule.waitUntil(5000) { core.ruleCards().size == 1 } }.getOrElse { failure ->
            val jobs = runBlocking { core.env.jobStore.all() }.map { it.status to it.lastError }
            val calls = world.engine.calls.map { it.spec.feature }
            throw AssertionError("The rule card did not save. Jobs: $jobs. Model calls: $calls.", failure)
        }
        see("RULES FROM YOUR PAGES")
        see("Pay stub")
        see(rulePage.rows("expected").single().str("quote"))
        rule.onNode(hasText("Example source") and
            SemanticsMatcher.keyNotDefined(SemanticsProperties.EditableText)).assertExists()
        chip("Rule card", "In the cloud")

        tap("Back", scroll = false)
        tap("Pay stubs")
        rule.onNodeWithText("Nov 2 to Nov 15", substring = true).performScrollTo().performClick()
        tap("Write to payroll")
        tap("Write")
        waitForPreview()
        rule.onNodeWithTag("up-send").performScrollTo().performClick()
        see("HOURS FOR NOV 2 TO NOV 15")
        rule.onNodeWithText("\$52.50", substring = true).assertExists()
        chip("Note to payroll", "In the cloud")
        assertEquals(listOf(RULE_READER, PAYROLL_NOTE),
            world.engine.calls.filter { it.spec.mode == Mode.ONLY_IN_CLOUD }.map { it.spec.feature })
    }
}
