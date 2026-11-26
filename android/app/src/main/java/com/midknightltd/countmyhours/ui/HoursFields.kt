package com.midknightltd.countmyhours.ui

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.text.input.KeyboardType
import com.midknightltd.countmyhours.logic.*
import java.time.ZoneId
import kotlinx.serialization.json.*

internal fun hoursZone() = ZoneId.systemDefault().id

@Composable
internal fun HoursText(value: String, small: Boolean = false, modifier: Modifier = Modifier) {
    Text(value, modifier = modifier, style = if (small) Type.small else Type.body, color = Tokens.p.text)
}

@Composable
internal fun HoursField(label: String, value: String, set: (String) -> Unit, keyboard: KeyboardType = KeyboardType.Text) {
    HintField(label = label, value = value, onValueChange = set, placeholder = "", keyboardOptions = KeyboardOptions(keyboardType = keyboard))
}

@Composable
internal fun <T> HoursChoice(label: String, value: T, options: List<T>, display: (T) -> String, set: (T) -> Unit) {
    var open by remember { mutableStateOf(false) }
    FieldBox(label) {
        QuietButton(text = display(value), modifier = Modifier.fillMaxWidth(), onClick = { open = true })
        ThemedChoices(open, { open = false }, options, display) {
            set(it)
            open = false
        }
    }
}

@Composable
internal fun HoursDatePicker(label: String, value: String, today: String, set: (String) -> Unit) {
    var open by remember { mutableStateOf(false) }
    val selected = calendarDay(value)
    FieldBox(label) {
        QuietButton(text = selected?.let { formatDay(it.toString()) } ?: label, onClick = { open = true })
    }
    if (open) ThemedDatePicker(selected, requireNotNull(calendarDay(today)), { open = false }) {
        set(it.toString())
        open = false
    }
}

@Composable
private fun HoursTimePicker(label: String, value: String, initialHour: Int, modifier: Modifier = Modifier, set: (String) -> Unit) {
    var open by remember { mutableStateOf(false) }
    val time = if (clockTime.matches(value)) java.time.LocalTime.parse(value) else java.time.LocalTime.of(initialHour, 0)
    FieldBox(label) {
        QuietButton(text = value.takeIf(clockTime::matches)?.let { formatTime("T$it") } ?: label,
            onClick = { open = true }, modifier = modifier)
    }
    if (open) ThemedTimePicker(label, time, { open = false }) {
        set(it.toString())
        open = false
    }
}

internal data class ShiftFields(val date: String, val start: String = "", val end: String = "", val pause: String = "0") {
    fun proposal(original: JsonObject? = null): JsonObject? {
        val minutes = pause.toIntOrNull()?.takeIf { it >= 0 } ?: return null
        if (original != null && date == original.word("date") && start == original.word("start")?.substring(11, 16) &&
            end == original.word("end")?.substring(11, 16)) {
            return original.with("unpaid_break_min" to JsonPrimitive(minutes)).takeIf { shiftMinutes(it) != null }
        }
        return if (start == end) null else shiftFromTimes(date, start, end, minutes, hoursZone())
    }

    companion object {
        fun from(row: JsonObject) = ShiftFields(row.word("date").orEmpty(), row.word("start").orEmpty().substring(11, 16),
            row.word("end").orEmpty().substring(11, 16), row.word("unpaid_break_min").orEmpty())
    }
}

/** The shift's date and times as rows of a punch card (date, start, end, unpaid break), each with its icon. */
@Composable
internal fun ShiftEditor(fields: ShiftFields, screen: String, today: String, startFocus: FocusRequester? = null, lead: (@Composable () -> Unit)? = null, set: (ShiftFields) -> Unit) {
    var picking by remember { mutableStateOf<String?>(null) }
    val selected = calendarDay(fields.date)
    val modifier = if (startFocus == null) Modifier else Modifier.focusRequester(startFocus).focusProperties { canFocus = true }
    fun timeOf(value: String, hour: Int) = if (clockTime.matches(value)) java.time.LocalTime.parse(value) else java.time.LocalTime.of(hour, 0)
    PunchCard(tag = "shift-card") {
        lead?.invoke()
        // With no date the row says so: it showed its own name twice, "Date  Date".
        PunchRow("event", S("$screen.date"), selected?.let { formatDay(it.toString()) } ?: S("common.real_date"), divider = false) {
            picking = "date"
        }
        PunchRow("schedule", S("$screen.start"), fields.start.takeIf(clockTime::matches)?.let { formatTime("T$it") } ?: "--", modifier) { picking = "start" }
        PunchRow("schedule", S("$screen.end"), fields.end.takeIf(clockTime::matches)?.let { formatTime("T$it") } ?: "--") { picking = "end" }
        PunchFieldRow("edit", S("$screen.break"), fields.pause, { set(fields.copy(pause = it)) }, KeyboardOptions(keyboardType = KeyboardType.Number))
    }
    when (picking) {
        "date" -> ThemedDatePicker(selected, requireNotNull(calendarDay(today)), { picking = null }) { set(fields.copy(date = it.toString())); picking = null }
        "start" -> ThemedTimePicker(S("$screen.start"), timeOf(fields.start, 9), { picking = null }) { set(fields.copy(start = it.toString())); picking = null }
        "end" -> ThemedTimePicker(S("$screen.end"), timeOf(fields.end, 17), { picking = null }) { set(fields.copy(end = it.toString())); picking = null }
    }
}

/**
 * When something was entered or changed, as the person's clock read it: a stored UTC stamp ("...Z") is shown in the
 * device's zone. A stamp with its own offset is already wall time.
 */
internal fun stampLabel(stamp: String): String = runCatching {
    val wall = if (!stamp.endsWith("Z")) stamp
    else java.time.Instant.parse(stamp).atZone(ZoneId.systemDefault()).toLocalDateTime().toString()
    formatDay(wall) + ", " + formatTime(wall)
}.getOrDefault("")

private val isoDay = Regex("""\b\d{4}-\d{2}-\d{2}\b""")
private val wordDash = Regex("""(\p{L})\s*[-\u2010-\u2015]\s*(?=\p{L})""")

internal fun displayWords(text: String): String = wordDash.replace(
    isoDay.replace(text) { if (calendarDay(it.value) == null) it.value.replace('-', '/') else formatDay(it.value) }, "$1 ",
)

internal fun shiftLabel(row: JsonObject): String =
    formatDay(row.word("date").orEmpty()) + "  " + formatTimeRange(row.word("start").orEmpty(), row.word("end").orEmpty())

