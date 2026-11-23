package com.midknightltd.countmyhours.data

import com.midknightltd.countmyhours.debug.DebugWorld
import com.midknightltd.countmyhours.debug.FakeDeviceControl
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.countmyhours.logic.*
import com.midknightltd.countmyhours.ui.Seed
import com.midknightltd.hybridkit.preview.Decision
import com.midknightltd.hybridkit.queue.JobStatus
import kotlinx.coroutines.async
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.*
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.*

@RunWith(RobolectricTestRunner::class)

class JourneyTest {
    @BeforeTest fun resources() { TestShared.install(); Shared.clear() }

    @Test fun twoWeeksStubNoteAndExport() = runTest {
        val world = DebugWorld(backgroundScope, signedIn = true,
            device = FakeDeviceControl(DeviceStatus.AVAILABLE), world = FakeWorld(deviceAvailable = true))
        val core = world.core
        core.start()
        Seed.workspace(core)
        val settings = HoursSettings(1500, "USD", "biweekly", "2026-03-01", 1, OvertimeRule("weekly", 40.0, 1.5), 0)
        for ((date, end) in listOf("02" to "17:00", "04" to "17:00", "06" to "17:00", "10" to "17:00", "13" to "12:30")) {
            val day = "2026-03-$date"
            val row = buildJsonObject {
                put("shifts", JsonArray(listOf(buildJsonObject {
                    put("day_ref", day); put("start", "09:00"); put("end", end); put("break_min", 0)
                    put("quotes", buildJsonObject { put("start", "09:00"); put("end", end) })
                })))
            }
            val line = "$day 09:00 to $end"
            world.engine.script(FakeAnswer(SHIFT_READER, match = line, obj = row))
            val checked = core.readShiftLine(line, day, "America/New_York").shifts
            assertNotNull(core.saveShift(assertNotNull(checked).single(), "typed"))
        }
        val row = TestShared.fixture("ai/f3_stubs.json").rows("cases").first()
        world.engine.script(FakeAnswer(STUB_READER, obj = row.obj("answer")), FakeAnswer(PAYROLL_NOTE, obj = builtinNote()))
        val checked = assertNotNull(core.readStub(row.str("text")))
        val stub = core.saveStub(checked, settings, "device", stubText = row.str("text"), zone = "America/New_York")
        assertNotNull(stub)
        val report = core.hoursReport(stub, settings, "America/New_York")
        assertEquals("Paid 32 h. You logged 35.5 h. \$52.50 short.", report.gap.line)
        val values = report.noteValues("Worker", "Payroll")
        val note = assertNotNull(fillNote(core.writePayrollNote(report.gap.state), values))
        assertTrue(note.str("body").contains("\$52.50"))
        assertTrue(core.markPayrollNoteSent(stub.str("id")))
        assertTrue(core.payrollNoteSent(stub.str("id")))
        val records = core.shiftRecords()
        assertEquals(5, records.size)
        val csv = buildCsv(records)
        records.forEach { assertTrue(csv.contains(it.shift.str("entered_at"))) }
        val context = androidx.test.core.app.ApplicationProvider.getApplicationContext<android.content.Context>()
        val pdf = buildPdf(context, records)
        assertEquals("%PDF-", pdf.take(5).toByteArray().decodeToString())
        com.tom_roush.pdfbox.pdmodel.PDDocument.load(pdf).use { document ->
            val exported = com.tom_roush.pdfbox.text.PDFTextStripper().getText(document)
            records.forEach { assertTrue(exported.contains(it.shift.str("entered_at"))) }
        }
    }

    @Test fun offlineWithoutModelAndOvertimeAtLimit() = runTest {
        val world = DebugWorld(backgroundScope, online = false)
        val core = world.core
        core.start()
        Seed.workspace(core)
        val noTimes = TestShared.fixture("ai/f1_lines.json").rows("cases").first { it["expected"] == JsonArray(emptyList()) }
        assertEquals(emptyList(), checkShiftLine(noTimes.str("line"), noTimes.obj("answer"), noTimes.str("today"), noTimes.str("zone")))
        assertNull(core.readStub("stub text"))
        val off = "2026-03-02"
        repeat(5) { day ->
            val date = java.time.LocalDate.parse(off).plusDays(day.toLong()).toString()
            assertNotNull(core.saveShift(buildJsonObject {
                put("date", date); put("start", "${date}T09:00:00Z"); put("end", "${date}T17:00:00Z"); put("unpaid_break_min", 0)
            }, "picker"))
        }
        val total = payTotals(core.shiftRecords().map { it.shift }, 1, OvertimeRule("weekly", 40.0, 1.5), 1500)
        assertEquals(2400, total.loggedMinutes)
        assertEquals(0, total.overtimeMinutes)
        assertTrue(world.engine.calls.none { it.spec.mode.canUseCloud })
        assertTrue(core.env.jobStore.all().isEmpty())
    }

    @OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)
    @Test fun approvedRulesWaitOfflineAndSaveOnlySupportedCardsAfterReconnect() = runTest {
        val fixture = TestShared.fixture("ai/f4_good.json")
        val text = fixture.str("text")
        val answer = fixture.obj("answer").with("cards" to JsonArray(fixture.obj("answer").rows("cards") + buildJsonObject {
            put("topic", "overtime")
            put("quote", "This wording is absent from the page.")
        }))
        val world = DebugWorld(backgroundScope, online = false,
            answers = listOf(FakeAnswer(RULE_READER, match = text, obj = answer)))
        val core = world.core
        core.start()
        Seed.workspace(core)
        core.answerEligibility(true, "US")
        core.setCloudHelp(true)

        val reading = async { core.queueRulePage(text, "Example source") }
        runCurrent()
        val preview = assertNotNull(core.sheetFlow.value)
        assertEquals(text, preview.payload.text)
        assertTrue(world.engine.calls.isEmpty())
        preview.answer.complete(Decision.SEND)
        val id = assertNotNull(reading.await())
        val queued = core.env.jobStore.all().single()
        assertEquals(id, queued.id)
        assertEquals(JobStatus.WAITING, queued.status)
        assertNull(queued.payload)
        assertNotNull(queued.payloadRef)
        assertTrue(world.engine.calls.isEmpty())

        world.setOnline(true)
        core.onSignal()
        assertEquals(JobStatus.DONE, core.env.jobStore.all().single().status)
        assertEquals(fixture.rows("expected").single().str("quote"), core.ruleCards().single().str("quote"))
        assertEquals(1, world.engine.calls.size)
    }

    @OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)
    @Test fun aDeviceReadSourceAndItsChipSurviveCoreRestart() = runTest {
        val fixture = TestShared.fixture("ai/f4_good.json")
        val text = fixture.str("text")
        val world = DebugWorld(backgroundScope, online = false,
            answers = listOf(FakeAnswer(RULE_READER, match = text, obj = fixture.obj("answer"))))
        val core = world.core
        core.start()
        Seed.workspace(core)
        core.answerEligibility(true, "US")
        core.setCloudHelp(true)

        val reading = async { core.queueRulePage(text, "Example source") }
        runCurrent()
        assertNotNull(core.sheetFlow.value).answer.complete(Decision.SEND)
        assertNotNull(reading.await())
        world.setOnline(true)
        core.onSignal()
        val card = core.ruleCards().single()
        val key = "cards/${card.str("id")}"
        assertTrue(core.savePrivate { it.copy(ruleCardSources = it.ruleCardSources + (key to "device")) })

        val restarted = Core(world.env)
        assertEquals("device", restarted.privateData.value.ruleCardSources[key])
        assertEquals("On this device", com.midknightltd.countmyhours.ui.sourceChipLabel(
            restarted.privateData.value.ruleCardSources[key]))
        assertFalse(StoreJson.encodeToString(Workspace.serializer(), restarted.workspace.value).contains("ruleCardSources"))
        assertFalse(restarted.cloudRecord("uid-test", key)?.toString()?.contains("device") == true)
    }

    @OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)
    @Test fun deleteMyDataRemovesSavedRuleCardSources() = runTest {
        val fixture = TestShared.fixture("ai/f4_good.json")
        val text = fixture.str("text")
        val world = DebugWorld(backgroundScope, online = false,
            answers = listOf(FakeAnswer(RULE_READER, match = text, obj = fixture.obj("answer"))))
        val core = world.core
        core.start()
        Seed.workspace(core)
        core.answerEligibility(true, "US")
        core.setCloudHelp(true)

        val reading = async { core.queueRulePage(text, "Example source") }
        runCurrent()
        assertNotNull(core.sheetFlow.value).answer.complete(Decision.SEND)
        assertNotNull(reading.await())
        world.setOnline(true)
        core.onSignal()
        assertTrue(core.privateData.value.ruleCardSources.isNotEmpty())

        assertTrue(core.deleteMyData(cloud = false))
        assertTrue(core.privateData.value.ruleCardSources.isEmpty())
        assertTrue(world.env.store.loadPrivate().ruleCardSources.isEmpty())
    }
}
