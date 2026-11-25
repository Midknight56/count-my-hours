package com.midknightltd.countmyhours.data

import com.midknightltd.countmyhours.debug.DebugWorld
import com.midknightltd.countmyhours.debug.FakeDeviceControl
import com.midknightltd.countmyhours.logic.TestShared
import com.midknightltd.countmyhours.logic.builtinNote
import com.midknightltd.countmyhours.logic.checkNote
import com.midknightltd.countmyhours.logic.fillNote
import com.midknightltd.countmyhours.ui.Seed
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

/**
 * The payroll note the phone model wrote on a real phone (25 Nov): the facts run together on one line with no labels,
 * and it was signed "[Your Name]". The file under pixel/ is that note with the filled values put back as their slots
 * (rebuilt from the phone's screen).
 */
@RunWith(RobolectricTestRunner::class)
class NoteDevicePromptTest {
    private val real = javaClass.classLoader!!.getResource("pixel/f5_note_run_together.json")!!.readText()
    private val labelled = "Hello {{EMPLOYER}},\n\nPlease check my hours for {{PERIOD}}.\n\nLogged: {{HOURS_LOGGED}}\n" +
        "Paid: {{HOURS_PAID}}\nDifference: {{GAP_HOURS}}\nOver by: {{GAP_MONEY}}\n\nThank you,\n"

    @Before fun setUp() = TestShared.install()

    private fun note(body: String) = buildJsonObject { put("subject", "Hours for {{PERIOD}}"); put("body", body) }

    /** A phone with a model and no network. */
    private suspend fun phone(scope: CoroutineScope, answer: String): DebugWorld {
        val world = DebugWorld(scope, device = FakeDeviceControl(DeviceStatus.AVAILABLE),
            world = FakeWorld(deviceAvailable = true, online = false), online = false,
            answers = listOf(FakeAnswer(PAYROLL_NOTE, text = answer)))
        world.core.start()
        Seed.workspace(world.core)
        return world
    }

    @Test fun theNoteWithRunTogetherFactsIsNotShown() = runTest {
        val world = phone(backgroundScope, real)
        assertEquals(builtinNote(), world.core.writePayrollNote("over"))
    }

    @Test fun aNamePlaceholderBecomesTheSendersName() = runTest {
        val shown = phone(backgroundScope, note(labelled + "[Your Name]").toString()).core.writePayrollNote("over")
        assertEquals(labelled + "{{NAME}}", shown["body"]!!.jsonPrimitive.content)
        assertTrue(checkNote(shown))
        val filled = assertNotNull(fillNote(shown, mapOf("NAME" to "Sam Tester", "EMPLOYER" to "Pine Diner",
            "PERIOD" to "Nov 23 to Nov 29", "HOURS_LOGGED" to "7.5 h", "HOURS_PAID" to "32 h", "GAP_HOURS" to "24.5 h",
            "GAP_MONEY" to "$330.00")))
        assertTrue(filled["body"]!!.jsonPrimitive.content.endsWith("Thank you,\nSam Tester"))
    }

    @Test fun anyOtherBracketPlaceholderIsNotShown() = runTest {
        val world = phone(backgroundScope, note(labelled + "{{NAME}}\n[Your Phone Number]").toString())
        assertEquals(builtinNote(), world.core.writePayrollNote("over"))
    }

    @Test fun anEmployerPlaceholderIsNotShown() = runTest {
        val world = phone(backgroundScope, note(labelled.replace("{{EMPLOYER}}", "[Employer]") + "{{NAME}}").toString())
        assertEquals(builtinNote(), world.core.writePayrollNote("over"))
    }

    @Test fun thePromptShowsLabelledFactsForAnEndedPeriod() = runTest {
        for ((kind, label) in listOf("over" to "Over by", "short" to "Short by")) {
            val world = phone(backgroundScope, note(labelled + "{{NAME}}").toString())
            world.core.writePayrollNote(kind)
            val prompt = world.engine.calls.single().prompt
            assertTrue(prompt.contains("a pay period that has ended"), prompt)
            assertTrue(prompt.contains("$label: {{GAP_MONEY}}"), prompt)
            for (line in listOf("Logged: {{HOURS_LOGGED}}", "Paid: {{HOURS_PAID}}", "Difference: {{GAP_HOURS}}"))
                assertTrue(prompt.contains(line), prompt)
        }
    }

    /** A model that copies the example back gives a note a person can send: it must pass the check. */
    @Test fun theExampleItselfIsAGoodNote() = runTest {
        val first = phone(backgroundScope, note(labelled + "{{NAME}}").toString())
        first.core.writePayrollNote("short")
        val example = first.engine.calls.single().prompt.substringAfter("shaped like this:\n").trim()
        val shown: JsonObject = phone(backgroundScope, example).core.writePayrollNote("short")
        assertTrue(shown != builtinNote() && checkNote(shown), shown.toString())
        assertTrue(shown["body"]!!.jsonPrimitive.content.contains("Short by: {{GAP_MONEY}}\n"))
    }
}
