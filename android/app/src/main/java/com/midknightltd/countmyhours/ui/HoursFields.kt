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
internal fun HoursText(value: String, small: Boolean = false) {
    Text(value, style = if (small) Type.small else Type.body, color = Tokens.p.text)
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

@Composable
internal fun ShiftEditor(fields: ShiftFields, screen: String, today: String, startFocus: FocusRequester? = null, set: (ShiftFields) -> Unit) {
    HoursDatePicker(S("$screen.date"), fields.date, today) { set(fields.copy(date = it)) }
    val modifier = if (startFocus == null) Modifier else Modifier.focusRequester(startFocus).focusProperties { canFocus = true }
    HoursTimePicker(S("$screen.start"), fields.start, 9, modifier) { set(fields.copy(start = it)) }
    HoursTimePicker(S("$screen.end"), fields.end, 17) { set(fields.copy(end = it)) }
    HoursField(S("$screen.break"), fields.pause, { set(fields.copy(pause = it)) }, KeyboardType.Number)
}

internal fun stampLabel(stamp: String): String =
    runCatching { formatDay(stamp) + ", " + formatTime(stamp) }.getOrDefault("")

private val isoDay = Regex("""\b\d{4}-\d{2}-\d{2}\b""")
private val wordDash = Regex("""(\p{L})\s*[-\u2010-\u2015]\s*(?=\p{L})""")

internal fun displayWords(text: String): String = wordDash.replace(
    isoDay.replace(text) { if (calendarDay(it.value) == null) it.value.replace('-', '/') else formatDay(it.value) }, "$1 ",
)

internal fun shiftLabel(row: JsonObject): String =
    formatDay(row.word("date").orEmpty()) + "  " + formatTimeRange(row.word("start").orEmpty(), row.word("end").orEmpty())

