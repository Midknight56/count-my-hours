package com.midknightltd.countmyhours.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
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
        // The time box's chosen half of the day: Material's own pink otherwise.
        tertiaryContainer = color.main, onTertiaryContainer = color.mainText,
        surface = color.surface, onSurface = color.text, onSurfaceVariant = color.secondText,
        surfaceContainerHigh = color.surface, surfaceContainerHighest = color.raised,
        outline = color.line, error = color.error,
    ), content = content)
}

/** The width of the system date box, and the largest text the fixed boxes of each picker hold. */
private const val DATE_BOX_DP = 360
private const val DATE_TEXT = 1.2f
private const val TIME_TEXT = 1f

/**
 * The system pickers have fixed sizes (a 360 dp date box, 80 dp time boxes): larger text was clipped inside them, and a
 * 320 dp phone cut the date box, Done with it. Inside a picker text draws at most [maxText] times (the time digits are
 * already very large), and a box wider than the phone ([boxDp]) is drawn smaller to fit.
 */
@Composable
private fun PickerSize(maxText: Float, boxDp: Int = 0, content: @Composable () -> Unit) {
    val density = LocalDensity.current
    val phone = LocalConfiguration.current.screenWidthDp
    val fit = if (boxDp > phone) phone.toFloat() / boxDp else 1f
    CompositionLocalProvider(
        LocalDensity provides Density(density.density * fit, density.fontScale.coerceAtMost(maxText)),
        content = content,
    )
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
        // Our own window in place of DatePickerDialog: the sizes above must be set inside the window to count.
        Dialog(onDismissRequest = dismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
            PickerSize(DATE_TEXT, DATE_BOX_DP) {
                Surface(modifier = Modifier.requiredWidth(DATE_BOX_DP.dp), shape = DatePickerDefaults.shape, color = Tokens.p.surface) {
                    Column {
                        Box(Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState())) {
                            DatePicker(state = state, showModeToggle = false, colors = DatePickerDefaults.colors(containerColor = Tokens.p.surface))
                        }
                        // The system box's own room round its buttons: 6 at the end, 8 below.
                        Row(Modifier.align(Alignment.End).padding(end = 6.dp, bottom = 8.dp), horizontalArrangement = Arrangement.spacedBy(Tokens.inner)) {
                            QuietButton(text = S("common.cancel"), onClick = dismiss)
                            QuietButton(text = S("common.done"), enabled = state.selectedDateMillis != null, onClick = {
                                state.selectedDateMillis?.let { save(Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate()) }
                            })
                        }
                    }
                }
            }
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
            text = { PickerSize(TIME_TEXT) { TimePicker(state = state) } },
            confirmButton = { QuietButton(text = S("common.done"), onClick = { save(LocalTime.of(state.hour, state.minute)) }) },
            dismissButton = { QuietButton(text = S("common.cancel"), onClick = dismiss) },
        )
    }
}
