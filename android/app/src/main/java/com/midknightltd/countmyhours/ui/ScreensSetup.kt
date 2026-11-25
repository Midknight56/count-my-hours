package com.midknightltd.countmyhours.ui

import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.text.input.KeyboardType
import com.midknightltd.countmyhours.data.*
import com.midknightltd.countmyhours.logic.*
import java.util.Currency

private val weekKeys = listOf(
    "s02.sunday", "s02.monday", "s02.tuesday", "s02.wednesday", "s02.thursday",
    "s02.friday", "s02.saturday",
)

@Composable
fun SetupScreen(core: Core, nav: NavState) {
    val pack = remember { federalRule() }
    val preset = remember(pack) { OvertimeRule.from(pack) }
    var name by rememberSaveable { mutableStateOf("") }
    var rate by rememberSaveable { mutableStateOf("") }
    var currency by rememberSaveable { mutableStateOf("USD") }
    var period by rememberSaveable { mutableStateOf("weekly") }
    var anchor by rememberSaveable { mutableStateOf(core.today()) }
    var week by rememberSaveable { mutableIntStateOf(1) }
    var custom by rememberSaveable { mutableStateOf(false) }
    var kind by rememberSaveable { mutableStateOf("weekly") }
    var threshold by rememberSaveable { mutableStateOf(preset.thresholdHours.toString()) }
    var multiplier by rememberSaveable { mutableStateOf(preset.multiplier.toString()) }
    var rounding by rememberSaveable { mutableIntStateOf(0) }
    var own by rememberSaveable { mutableStateOf("") }
    var employer by rememberSaveable { mutableStateOf("") }
    var error by rememberSaveable { mutableStateOf<String?>(null) }
    val currencies = remember { Currency.getAvailableCurrencies().map { it.currencyCode }.sorted() }
    val clean = name.trim()
    val canStart = clean.codePointCount(0, clean.length) in 1..60

    ScreenFrame(title = S("s02.title")) {
        HintField(label = S("setup.name"), value = name, onValueChange = { name = it }, placeholder = S.nameHint())
        HoursField(S("s02.rate"), rate, { rate = it }, KeyboardType.Decimal)
        HoursChoice(S("s02.currency"), currency, currencies, { it }, { currency = it })
        HoursChoice(S("s02.period"), period, periodKinds, { S("s02.period_$it") }, { period = it })
        HoursDatePicker(S("s02.anchor"), anchor, core.today()) { anchor = it }
        HoursChoice(S("s02.week_start"), week, weekKeys.indices.toList(), { S(weekKeys[it]) }, { week = it })
        HoursChoice(S("s02.overtime"), custom, listOf(false, true),
            { S(if (it) "s02.custom" else "s02.preset") }, { custom = it })
        SectionTitle(S("s02.source"))
        RuleSource(pack)
        pack.objects("additional_sources").forEach { RuleSource(it) }
        if (custom) {
            HoursChoice(S("s02.custom"), kind, listOf("none", "weekly", "daily"), { S("s02.$it") }, { kind = it })
            if (kind != "none") {
                HoursField(S("s02.threshold"), threshold, { threshold = it }, KeyboardType.Decimal)
                HoursField(S("s02.multiplier"), multiplier, { multiplier = it }, KeyboardType.Decimal)
            }
        }
        HoursChoice(S("s02.rounding"), rounding, listOf(0, 5, 6, 15),
            { if (it == 0) S("s02.rounding_off") else S("s02.rounding_minutes", "minutes" to it) }, { rounding = it })
        HoursField(S("s02.own_name"), own, { own = it })
        HoursField(S("s02.employer_name"), employer, { employer = it })
        error?.let { ErrorLine(S(it)) }
        // Start is off until the workspace has a name: say why.
        if (!canStart) HoursText(S(if (clean.isEmpty()) "setup.name_required" else "setup.name_too_long"), small = true)
        ActionButton(text = S("s02.start"), primary = true, enabled = canStart, onClick = {
            val cents = units(rate, 100)
            val limit = threshold.toDoubleOrNull()
            val times = multiplier.toDoubleOrNull()
            val rule = when {
                !custom -> preset
                kind == "none" -> OvertimeRule(kind)
                limit == null || !limit.isFinite() || limit < 0 || limit * 60 > Int.MAX_VALUE ||
                    times == null || !times.isFinite() || times < 1 -> null
                else -> OvertimeRule(kind, limit, times)
            }
            if (core.workspace.value.record != null) {
                nav.replace(Screen.Main())
            } else if (cents == null || rule == null) {
                error = "s02.invalid"
            } else if (core.createHoursWorkspace(clean, HoursSettings(cents, currency, period, anchor, week, rule, rounding), own, employer)) {
                nav.replace(Screen.Main())
            } else error = "setup.save_failed"
        })
    }
}
