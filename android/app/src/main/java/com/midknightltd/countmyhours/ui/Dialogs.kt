package com.midknightltd.countmyhours.ui

import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneOffset

/**
 * The one dialog of the app. Material's AlertDialog draws its own default box when no colours are given, and the app
 * sets no Material colour scheme, so the box came out cream under light text (Pixel 6 report, 19 Nov). Every dialog
 * goes through here, and DialogContrastTest fails on a direct AlertDialog call anywhere else in ui/.
 */
@Composable
fun ThemedDialog(
    onDismissRequest: () -> Unit,
    confirmButton: @Composable () -> Unit,
    modifier: Modifier = Modifier,
    dismissButton: (@Composable () -> Unit)? = null,
    title: (@Composable () -> Unit)? = null,
    text: (@Composable () -> Unit)? = null,
) {
    AlertDialog(
        onDismissRequest = onDismissRequest,
        confirmButton = confirmButton,
        modifier = modifier,
        dismissButton = dismissButton,
        title = title,
        text = text,
        containerColor = Tokens.p.surface,
        titleContentColor = Tokens.p.text,
        textContentColor = Tokens.p.text,
        iconContentColor = Tokens.p.text,
    )
}

@Composable
internal fun <T> ThemedChoices(
    open: Boolean, dismiss: () -> Unit, options: List<T>, display: (T) -> String, select: (T) -> Unit,
) {
    DropdownMenu(expanded = open, onDismissRequest = dismiss, containerColor = Tokens.p.surface) {
        options.forEach { option ->
            DropdownMenuItem(text = { HoursText(display(option)) }, onClick = { select(option) })
        }
    }
}

@Composable
private fun PickerTheme(content: @Composable () -> Unit) {
    val color = Tokens.p
    val base = if (color.dark) darkColorScheme() else lightColorScheme()
    MaterialTheme(colorScheme = base.copy(
        primary = color.main, onPrimary = color.mainText,
        primaryContainer = color.raised, onPrimaryContainer = color.text,
        secondaryContainer = color.raised, onSecondaryContainer = color.text,
        surface = color.surface, onSurface = color.text, onSurfaceVariant = color.secondText,
        surfaceContainerHigh = color.surface, surfaceContainerHighest = color.raised,
        outline = color.line, error = color.error,
    ), content = content)
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ThemedDatePicker(selected: LocalDate?, today: LocalDate, dismiss: () -> Unit, save: (LocalDate) -> Unit) {
    PickerTheme {
        fun millis(day: LocalDate) = day.atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli()
        val state = rememberDatePickerState(
            initialSelectedDateMillis = selected?.let(::millis),
            initialDisplayedMonthMillis = millis(selected ?: today),
            yearRange = 1..9999,
        )
        DatePickerDialog(
            onDismissRequest = dismiss,
            colors = DatePickerDefaults.colors(containerColor = Tokens.p.surface),
            confirmButton = {
                QuietButton(text = S("common.done"), enabled = state.selectedDateMillis != null, onClick = {
                    state.selectedDateMillis?.let { save(Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate()) }
                })
            },
            dismissButton = { QuietButton(text = S("common.cancel"), onClick = dismiss) },
        ) {
            DatePicker(state = state, showModeToggle = false, colors = DatePickerDefaults.colors(containerColor = Tokens.p.surface))
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ThemedTimePicker(label: String, initial: LocalTime, dismiss: () -> Unit, save: (LocalTime) -> Unit) {
    PickerTheme {
        val state = rememberTimePickerState(initialHour = initial.hour, initialMinute = initial.minute, is24Hour = false)
        ThemedDialog(
            onDismissRequest = dismiss,
            title = { HoursText(label) },
            text = { TimePicker(state = state) },
            confirmButton = { QuietButton(text = S("common.done"), onClick = { save(LocalTime.of(state.hour, state.minute)) }) },
            dismissButton = { QuietButton(text = S("common.cancel"), onClick = dismiss) },
        )
    }
}
