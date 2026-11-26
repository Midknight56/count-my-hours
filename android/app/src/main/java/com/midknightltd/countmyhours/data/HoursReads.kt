package com.midknightltd.countmyhours.data

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import com.midknightltd.countmyhours.logic.*
import com.midknightltd.hybridkit.ai.KitPrompt
import com.midknightltd.hybridkit.ai.Reject
import com.midknightltd.hybridkit.ai.RunResult
import com.midknightltd.hybridkit.core.FailureKind
import com.midknightltd.hybridkit.core.KitFailure
import com.midknightltd.hybridkit.core.Side
import com.midknightltd.hybridkit.guard.LeftOut
import com.midknightltd.hybridkit.preview.Decision
import com.midknightltd.hybridkit.preview.Payload
import com.midknightltd.hybridkit.preview.PersonalDataLeak
import com.midknightltd.hybridkit.text.plainAnswer
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.json.*

private val holes = Regex("""\{([a-z_]+)\}""")
private val email = Regex("""[\w.+-]+@[\w-]+\.[\w.]+""")
private val phone = Regex("""\+?\d(?:[\s.()-]*\d){9,}""")

internal fun filledPrompt(id: String, values: Map<String, String> = emptyMap()): String =
    holes.replace(Shared.text("prompts/$id.txt").trimEnd()) { values[it.groupValues[1]] ?: it.value }

internal suspend fun Core.approveHoursText(id: String, text: String): Boolean = try {
    whatGoesUp.ask(Payload(id, text), alwaysAsk = true) == Decision.SEND
} catch (_: PersonalDataLeak) {
    false
}

internal data class HoursAnswer(val data: JsonObject?, val failure: KitFailure?, val source: String?,
    val leftOut: List<LeftOut> = emptyList())
internal data class HoursRead<T>(val value: T, val source: String?, val leftOut: List<LeftOut> = emptyList())

internal suspend fun Core.checkedHours(
    id: String, prompt: KitPrompt, side: Side, check: (JsonObject) -> Boolean,
    shapeValues: Map<String, String> = emptyMap(),
    run: suspend (KitPrompt) -> RunResult<String>,
): HoursAnswer {
    val schema = featureSchema(id)
    // The phone model copied a whole schema in the prompt back as its answer, so it is shown a short shape instead.
    // The shift line and the schedule have their own device prompts, each with one example. The schema guard below
    // still checks every answer.
    val request = if (side == Side.DEVICE && id != SHIFT_READER && id != SCHEDULE_READER) {
        prompt.plus(filledPrompt("${id}_shape", shapeValues))
    } else prompt
    val feature = router.feature(id)
    var replySide: Side? = null
    var parsed: HoursShape? = null
    val result = router.checkedWithReason(id, request, { next, _ ->
        run(next).also { replySide = (it as? RunResult.Ok<String>)?.reply?.side }
    }, { text ->
        val repair = side == Side.DEVICE && replySide == Side.DEVICE && feature.deviceSalvage
        val row = guard.checkedHoursShape(schema, text, repair) { path, value ->
            feature.deviceRetype?.invoke(path, value, prompt)
        }
        parsed = row
        when {
            row == null -> Reject("schema", "Use the requested answer shape.")
            !check(row.data) -> Reject("quote", "Keep only details supported by the source.")
            else -> null
        }
    })
    val accepted = parsed.takeIf { result.value != null && result.side == side }
    val data = accepted?.data
    val source = if (data == null) null else when (result.reply?.side) {
        Side.DEVICE -> "device"
        Side.CLOUD -> "cloud"
        else -> null
    }
    return HoursAnswer(data, result.failure, source, accepted?.leftOut.orEmpty())
}

private suspend fun Core.readHoursDevice(
    id: String, prompt: KitPrompt, check: (JsonObject) -> Boolean = { true },
): JsonObject? = readHoursDeviceAnswer(id, prompt, check = check).data

private suspend fun Core.readHoursDeviceAnswer(
    id: String, prompt: KitPrompt, shapeValues: Map<String, String> = emptyMap(),
    check: (JsonObject) -> Boolean = { true },
): HoursAnswer = checkedHours(id, prompt, Side.DEVICE, check, shapeValues) { router.text(id, it, Side.DEVICE) }

data class ShiftRead(val shifts: List<JsonObject>?, val source: String? = null, val leftOut: List<LeftOut> = emptyList())

suspend fun Core.readShiftLine(line: String, date: String, zone: String): ShiftRead {
    val max = env.configValue("line_max_chars")?.toIntOrNull()?.coerceIn(1, 300) ?: 300
    if (line.isBlank() || line.codePointCount(0, line.length) > max || calendarDay(date) == null) return ShiftRead(null)
    val workspaceId = workspace.value.record?.id ?: return ShiftRead(null)
    readShiftByRules(line, date, zone)?.let {
        logShiftRead("rules", it)
        return ShiftRead(it, "rules")
    }
    fun context(text: String) = mapOf("line" to text, "date" to date, "weekday" to weekdays[weekday(date)])
    fun prompt(context: Map<String, String>) = KitPrompt(filledPrompt(SHIFT_READER, context))
    fun checker(text: String): (JsonObject) -> Boolean = { row ->
        checkShiftLine(text, row, date, zone) != null
    }
    useShiftOnPhone()
    val device = withTimeoutOrNull(SHIFT_DEVICE_TIMEOUT_MS) {
        val onPhone = KitPrompt(filledPrompt("${SHIFT_READER}_device", context(line)))
        checkedHours(SHIFT_READER, onPhone, Side.DEVICE, checker(line)) {
            router.text(SHIFT_READER, it, Side.DEVICE)
        }
    }
    if (workspace.value.record?.id != workspaceId) return ShiftRead(null)
    if (device?.data != null) {
        val checked = checkShiftLine(line, device.data, date, zone)?.takeIf { it.isNotEmpty() }
        logShiftRead(if (checked == null) "none" else "device", checked)
        return ShiftRead(checked, "device".takeIf { checked != null }, device.leftOut)
    }

    fun preview(): JsonObject? {
        val sources = privateSources()
        val names = sources.first()
        val value = shiftCloudPreview(line, date, names) ?: return null
        val clean = value.word("line").orEmpty()
        if (sources.any { containsPrivate(clean, it) } ||
            sources.drop(1).any { containsPrivate(line, it.filterKeys { key -> key !in privateNameFields }) } ||
            email.containsMatchIn(clean) || phone.containsMatchIn(clean)) return null
        return value
    }

    val offered = if (device?.failure?.kind == FailureKind.DEVICE_MISSING && cloudOpen() && online) preview() else null
    if (offered != null && approveHoursText(SHIFT_READER, offered.word("line").orEmpty()) &&
        workspace.value.record?.id == workspaceId && cloudOpen() && online && preview() == offered) {
        val clean = offered.word("line").orEmpty()
        enableHoursCloud(SHIFT_READER)
        val cloud = checkedHours(SHIFT_READER, prompt(context(clean)), Side.CLOUD, checker(clean)) {
            router.text(SHIFT_READER, it, Side.CLOUD)
        }.data
        if (workspace.value.record?.id != workspaceId) return ShiftRead(null)
        val checked = cloud?.let { checkShiftLine(clean, it, date, zone) }?.takeIf { it.isNotEmpty() }
        logShiftRead(if (checked == null) "none" else "cloud", checked)
        return ShiftRead(checked, "cloud".takeIf { checked != null })
    }
    logShiftRead("none", null)
    return ShiftRead(null)
}

private fun Core.logShiftRead(source: String, rows: List<JsonObject>?) =
    telemetry.log("shift_read", mapOf("source" to source, "rows" to (rows?.size ?: 0).coerceAtMost(999),
        "result" to if (rows == null) "blocked" else "success"))

suspend fun Core.readStub(text: String? = null, image: Bitmap? = null): JsonObject? =
    readStubWithSource(text, image)?.value

internal suspend fun Core.readStubWithSource(text: String?, image: Bitmap?): HoursRead<JsonObject>? {
    if (text.isNullOrBlank() && image == null) return null
    val prompt = filledPrompt(STUB_READER) + if (image == null) "\n\n" + text.orEmpty() else ""
    val answer = readHoursDeviceAnswer(STUB_READER, KitPrompt(prompt, image, image?.byteCount ?: 0))
    val row = answer.data
    telemetry.log("stub_read", mapOf("source" to if (row == null) "none" else "device",
        "input" to if (image == null) "paste" else "photo", "result" to if (row == null) "blocked" else "success"))
    return row?.let { HoursRead(checkStub(it, text.takeIf { image == null }, device = true), answer.source) }
}

suspend fun Core.readSchedule(name: String, bytes: ByteArray): List<JsonObject>? =
    BitmapFactory.decodeByteArray(bytes, 0, bytes.size)?.let { readSchedule(name, it) }

suspend fun Core.readSchedule(name: String, image: Bitmap): List<JsonObject>? =
    readScheduleWithSource(name, image)?.value

internal suspend fun Core.readScheduleWithSource(name: String, image: Bitmap): HoursRead<List<JsonObject>>? {
    if (name.isBlank()) return null
    val path = hoursPrivateFile("schedule-name") ?: return null
    if (runCatching { env.store.putFile(path, name.trim().toByteArray()) }.isFailure) return null
    val prompt = filledPrompt("${SCHEDULE_READER}_device", mapOf("name_on_schedule" to name.trim()))
    val example = exampleDays(prompt)
    val answer = readHoursDeviceAnswer(SCHEDULE_READER, KitPrompt(prompt, image, image.byteCount),
        check = { checkSchedule(it, copied = true).toSet() != example })
    val rows = answer.data?.let { checkSchedule(it, copied = true) }
    telemetry.log("schedule_read", mapOf("source" to if (rows == null) "none" else "device",
        "rows" to (rows?.size ?: 0).coerceAtMost(999), "result" to if (rows.isNullOrEmpty()) "blocked" else "success"))
    return rows?.let {
        val missing = answer.leftOut.mapNotNull { entry -> entry.path.removePrefix("/days/").toIntOrNull() }.toSet()
        var index = -1
        val invalidDays = answer.data.objects("days").mapNotNull { row ->
            do { index++ } while (index in missing)
            if (usableScheduleDay(row.word("day").orEmpty())) null else LeftOut("/days/$index", row)
        }
        HoursRead(it, answer.source, answer.leftOut + invalidDays)
    }
}

private val namePlaceholder = Regex("""\[\s*(?:your |my )?(?:full )?name\s*]""", RegexOption.IGNORE_CASE)
/** Three or more slots in a row: the facts dumped on one line with no labels. */
private val slotRun = Regex("""(?:\{\{[A-Z_]+\}\}[ \t,;|]*){3}""")

/** The model signed with "[Your Name]": the sender's name slot goes there, and the app fills it. */
private fun JsonObject.signed(): JsonObject = JsonObject(this + listOf("subject", "body").mapNotNull { key ->
    word(key)?.let { key to JsonPrimitive(namePlaceholder.replace(it) { "{{NAME}}" }) }
})

/** A note a person can send as it is: every slot, no placeholder left in it, and no bare run of facts. */
private fun checkSendable(note: JsonObject): Boolean {
    val signed = note.signed()
    val words = listOf("subject", "body").joinToString("\n") { signed.word(it).orEmpty() }
    return checkNote(signed) && words.none { it in "[]<>" } && !slotRun.containsMatchIn(words)
}

/** The days of the prompt's own example. A model that hands all of them back has not read the picture. */
private fun exampleDays(prompt: String): Set<JsonObject> = checkSchedule(
    Json.parseToJsonElement(prompt.substringAfter("Example answer: ").substringBefore('\n')).jsonObject, copied = true,
).toSet()

/** The model's note as plain words: its subject and body are shown, copied and shared. */
private fun JsonObject.plainNote(): JsonObject = JsonObject(this + listOf("subject", "body").mapNotNull { key ->
    word(key)?.let { key to JsonPrimitive(plainAnswer(it)) }
})

suspend fun Core.writePayrollNote(kind: String): JsonObject = writePayrollNoteWithSource(kind).value

internal data class PayrollNoteRead(val value: JsonObject, val source: String?, val deviceTimedOut: Boolean = false)

internal suspend fun Core.writePayrollNoteWithSource(kind: String): PayrollNoteRead {
    val body = noteCloudBody(kind, "polite") ?: return PayrollNoteRead(builtinNote(), null)
    val text = body.toString()
    val prompt = KitPrompt(filledPrompt(PAYROLL_NOTE) + "\n\n" + text)
    val ws = workspace.value.record?.id
    val cloud = if (cloudOpen() && online && approveHoursText(PAYROLL_NOTE, text) &&
        cloudOpen() && online && ws == workspace.value.record?.id) {
        enableHoursCloud(PAYROLL_NOTE)
        checkedHours(PAYROLL_NOTE, prompt, Side.CLOUD, { checkSendable(it) }) {
            router.text(PAYROLL_NOTE, it, Side.CLOUD)
        }
    } else null
    val device = if (cloud?.data == null && ws == workspace.value.record?.id)
        readHoursDeviceAnswer(PAYROLL_NOTE, prompt,
            mapOf("money_label" to if (kind == "short") "Short by" else "Over by"), ::checkSendable) else null
    telemetry.log("payroll_note_write", mapOf("source" to when {
        cloud?.data != null -> "cloud"
        device?.data != null -> "device"
        else -> "builtin"
    }, "result" to "success"))
    val answer = cloud?.takeIf { it.data != null } ?: device
    return PayrollNoteRead(answer?.data?.signed()?.plainNote() ?: builtinNote(), answer?.source,
        deviceTimedOut = device?.failure?.kind == FailureKind.TIMEOUT)
}
