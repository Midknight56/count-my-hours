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
import com.midknightltd.hybridkit.preview.Decision
import com.midknightltd.hybridkit.preview.Payload
import com.midknightltd.hybridkit.preview.PersonalDataLeak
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

internal data class HoursAnswer(val data: JsonObject?, val failure: KitFailure?)

internal suspend fun Core.checkedHours(
    id: String, prompt: KitPrompt, side: Side, check: (JsonObject) -> Boolean,
    run: suspend (KitPrompt) -> RunResult<String>,
): HoursAnswer {
    val schema = featureSchema(id)
    val request = if (side == Side.DEVICE) {
        prompt.plus("Return only JSON. Answer shape: " + router.feature(id).answerSchema)
    } else prompt
    fun parse(text: String) = runCatching { Json.parseToJsonElement(text).jsonObject }.getOrNull()
    val result = router.checkedWithReason(id, request, { next, _ -> run(next) }, { text ->
        val row = parse(text)
        when {
            row == null || !guard.check(schema, row).ok -> Reject("schema", "Use the requested answer shape.")
            !check(row) -> Reject("quote", "Keep only details supported by the source.")
            else -> null
        }
    })
    return HoursAnswer(result.value?.takeIf { result.side == side }?.let(::parse), result.failure)
}

private suspend fun Core.readHoursDevice(
    id: String, prompt: KitPrompt, check: (JsonObject) -> Boolean = { true },
): JsonObject? = checkedHours(id, prompt, Side.DEVICE, check) { router.text(id, it, Side.DEVICE) }.data

data class ShiftRead(val shifts: List<JsonObject>?, val source: String? = null)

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
    val device = withTimeoutOrNull(SHIFT_DEVICE_TIMEOUT_MS) {
        checkedHours(SHIFT_READER, prompt(context(line)), Side.DEVICE, checker(line)) {
            router.text(SHIFT_READER, it, Side.DEVICE)
        }
    }
    if (workspace.value.record?.id != workspaceId) return ShiftRead(null)
    if (device?.data != null) {
        val checked = checkShiftLine(line, device.data, date, zone)?.takeIf { it.isNotEmpty() }
        logShiftRead(if (checked == null) "none" else "device", checked)
        return ShiftRead(checked, "device".takeIf { checked != null })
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

suspend fun Core.readStub(text: String? = null, image: Bitmap? = null): JsonObject? {
    if (text.isNullOrBlank() && image == null) return null
    val prompt = filledPrompt(STUB_READER) + if (image == null) "\n\n" + text.orEmpty() else ""
    val row = readHoursDevice(STUB_READER, KitPrompt(prompt, image, image?.byteCount ?: 0))
    telemetry.log("stub_read", mapOf("source" to if (row == null) "none" else "device",
        "input" to if (image == null) "paste" else "photo", "result" to if (row == null) "blocked" else "success"))
    return row?.let { checkStub(it, text.takeIf { image == null }) }
}

suspend fun Core.readSchedule(name: String, bytes: ByteArray): List<JsonObject>? =
    BitmapFactory.decodeByteArray(bytes, 0, bytes.size)?.let { readSchedule(name, it) }

suspend fun Core.readSchedule(name: String, image: Bitmap): List<JsonObject>? {
    if (name.isBlank()) return null
    val path = hoursPrivateFile("schedule-name") ?: return null
    if (runCatching { env.store.putFile(path, name.trim().toByteArray()) }.isFailure) return null
    val prompt = filledPrompt(SCHEDULE_READER, mapOf("name_on_schedule" to name.trim()))
    val answer = readHoursDevice(SCHEDULE_READER, KitPrompt(prompt, image, image.byteCount))
    val rows = answer?.let(::checkSchedule)
    telemetry.log("schedule_read", mapOf("source" to if (rows == null) "none" else "device",
        "rows" to (rows?.size ?: 0).coerceAtMost(999), "result" to if (rows.isNullOrEmpty()) "blocked" else "success"))
    return rows
}

suspend fun Core.writePayrollNote(kind: String): JsonObject {
    val body = noteCloudBody(kind, "polite") ?: return builtinNote()
    val text = body.toString()
    val prompt = KitPrompt(filledPrompt(PAYROLL_NOTE) + "\n\n" + text)
    val ws = workspace.value.record?.id
    val cloud = if (cloudOpen() && online && approveHoursText(PAYROLL_NOTE, text) &&
        cloudOpen() && online && ws == workspace.value.record?.id) {
        enableHoursCloud(PAYROLL_NOTE)
        checkedHours(PAYROLL_NOTE, prompt, Side.CLOUD, ::checkNote) {
            router.text(PAYROLL_NOTE, it, Side.CLOUD)
        }.data
    } else null
    val device = if (cloud == null && ws == workspace.value.record?.id)
        readHoursDevice(PAYROLL_NOTE, prompt, ::checkNote) else null
    telemetry.log("payroll_note_write", mapOf("source" to when {
        cloud != null -> "cloud"
        device != null -> "device"
        else -> "builtin"
    }, "result" to "success"))
    return cloud ?: device ?: builtinNote()
}
