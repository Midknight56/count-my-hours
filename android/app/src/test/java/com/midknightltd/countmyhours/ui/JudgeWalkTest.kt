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
import org.robolectric.annotation.Config
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

@RunWith(RobolectricTestRunner::class)
class JudgeWalkTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    @get:Rule val sourceLabels = ErrorCollector()

    @Before fun install() = TestShared.install()
    @After fun close() = scope.cancel()

    private fun see(text: String) = rule.onNodeWithText(text).assertExists()
    // A screen title (a heading): the Week tab says Week too.
    private fun seeTitle(text: String) = rule.onNode(hasText(text) and SemanticsMatcher.keyIsDefined(androidx.compose.ui.semantics.SemanticsProperties.Heading)).assertExists()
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
        see("What goes up")
    }

    private fun chip(step: String, text: String) {
        if (rule.onAllNodesWithText(text).fetchSemanticsNodes().isEmpty()) {
            sourceLabels.addError(AssertionError("$step is missing $text"))
        }
    }

    private fun readShift(line: String, day: String, end: String, source: String) {
        tap("Add a shift")
        type("Type a line about your shift", line)
        tap("Read shift")
        see(day)
        see("9:00 AM")
        see(end)
        see(source)
        rule.onNodeWithTag("up-sheet").assertDoesNotExist()
    }

    @Test
    @Config(qualifiers = "w390dp-h844dp")
    fun judgeWalkAtPhoneSize() = judgeWalk()

    @Test
    @Config(qualifiers = "w1280dp-h800dp")
    fun judgeWalkAtDesktopSize() = judgeWalk()

    private fun judgeWalk() {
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
        seeTitle("Week")

        val settings = assertNotNull(core.hoursSettings())
        assertEquals("USD", settings.currency)
        assertEquals("2026-11-02", settings.anchor)
        assertEquals(1, settings.weekStart)

        tap("More", scroll = false)
        tap("On device model")
        see("Ready. Works with no signal.")
        tap("Back", scroll = false)
        tap("Week", scroll = false)

        rule.runOnIdle { world.setOnline(false) }
        see("Offline")
        val first = "2026-11-02: Started at 09:00 and finished at 17:30"
        world.engine.script(FakeAnswer(SHIFT_READER, match = first, obj = walkShift("2026-11-02", "17:30")))
        readShift(first, "Nov 2", "5:30 PM", "On this device")
        tap("Save", scroll = false) // pinned at the bottom
        seeTitle("Week")

        for (day in listOf("03", "09", "10")) {
            readShift("2026-11-$day 09:00 to 18:00", "Nov ${day.toInt()}", "6:00 PM", "Read by rules")
            tap("Save", scroll = false) // pinned at the bottom
            seeTitle("Week")
        }
        assertEquals(4, core.shiftRecords().size)
        tap("More", scroll = false)
        tap("Ledger")
        for ((side, count) in mapOf("device" to "1", "cloud" to "0", "waiting" to "0", "rejected" to "0")) {
            rule.onNodeWithTag("ledger-$SHIFT_READER-$side").assertTextEquals(count)
        }
        tap("Back", scroll = false)
        tap("Week", scroll = false)

        readShift("Worked Tuesday Nov 17 from 9 am to 5:30 pm, 30 min unpaid lunch",
            "Nov 17", "5:30 PM", "Read by rules")
        rule.onNodeWithContentDescription("Unpaid break").assertTextEquals("30")
        tap("Back", scroll = false)
        assertEquals(4, core.shiftRecords().size)

        tap("Check a pay stub")
        tap("Paste")
        type("Paste your pay stub", stubText)
        rule.onAllNodesWithText("Paste").onLast().performScrollTo().performClick()
        see("Check these fields against your stub.")
        see("On this device")
        rule.onNodeWithContentDescription("Regular hours").assertTextEquals("32.0")
        tap("Check pay stub")
        // The verdict shows its line as three sentences, each on its own line (the redesign's board).
        for (fact in listOf("Paid 32 h.", "You logged 35.5 h.", "\$52.50 short.")) see(fact)
        rule.onNodeWithTag("up-sheet").assertDoesNotExist()
        assertTrue(world.engine.calls.none { it.spec.mode.canUseCloud })
        assertTrue(runBlocking { core.env.jobStore.all() }.isEmpty())
        rule.runOnIdle { world.setOnline(true) }
        tap("Back", scroll = false)
        seeTitle("Week")

        tap("More", scroll = false)
        rule.onNodeWithText("Cloud help").performScrollTo().performClick()
        rule.onNodeWithTag("more-cloud-continue").performScrollTo().performClick()
        tap("Yes")
        rule.onNodeWithTag("country-US").performScrollTo().performClick()
        tap("Continue")
        assertTrue(core.online && core.cloudOpen())
        tap("Week", scroll = false)

        tap("More", scroll = false)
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
        see("Rules from your pages")
        see("Pay stub")
        see(rulePage.rows("expected").single().str("quote"))
        rule.onNode(hasText("Example source") and
            SemanticsMatcher.keyNotDefined(SemanticsProperties.EditableText)).assertExists()
        chip("Rule card", "In the cloud")

        tap("Back", scroll = false)
        tap("Stubs", scroll = false)
        rule.onNodeWithText("Nov 2 to Nov 15", substring = true).performScrollTo().performClick()
        tap("Write to payroll", scroll = false) // pinned at the bottom
        tap("Write")
        waitForPreview()
        rule.onNodeWithTag("up-send").performScrollTo().performClick()
        // The subject shows as written in its box (the note title was set in capitals before the redesign).
        see("Hours for Nov 2 to Nov 15")
        rule.onNodeWithText("\$52.50", substring = true).assertExists()
        chip("Note to payroll", "In the cloud")
        assertEquals(listOf(RULE_READER, PAYROLL_NOTE),
            world.engine.calls.filter { it.spec.mode == Mode.ONLY_IN_CLOUD }.map { it.spec.feature })
    }
}
