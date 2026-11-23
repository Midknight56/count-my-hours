package com.midknightltd.countmyhours.logic

import java.math.RoundingMode
import kotlinx.serialization.json.*

private const val MONTH = """(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:tember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\.?"""
private const val DAY = """\d{1,2}(?:st|nd|rd|th)?"""
private val dateToken = Regex("""\b(?:\d{4}[-/]\d{1,2}[-/]\d{1,2}|\d{1,2}[-/]\d{1,2}[-/]\d{4}|$MONTH\s+$DAY,?\s+\d{4}|$DAY\s+$MONTH,?\s+\d{4})\b""", RegexOption.IGNORE_CASE)
private val numberToken = Regex("""(?<![\w.,+-])(?:\d{1,3}(?:,\d{3})+|\d+)(?:\.\d+)?(?![\w.,]\d|\d)""")
val stubFields = linkedMapOf("period_start" to "period_start", "period_end" to "period_end",
    "regular_hours" to "regular_minutes", "overtime_hours" to "overtime_minutes", "rate" to "rate_cents", "gross" to "gross_cents")

fun units(value: String?, scale: Int, max: Int? = null): Int? {
    val number = value?.trim()?.toBigDecimalOrNull() ?: return null
    if (number.signum() < 0 || max != null && number > max.toBigDecimal()) return null
    return runCatching { (number * scale.toBigDecimal()).setScale(0, RoundingMode.HALF_UP).intValueExact() }.getOrNull()
}

private fun quoted(value: JsonPrimitive, quote: String) = buildJsonObject { put("value", value); put("quote", quote) }

fun checkStub(answer: JsonObject, source: String? = null): JsonObject {
    val fields = stubFields.mapValues { (key, _) ->
        val field = answer.shape(key) ?: return@mapValues JsonNull
        val quote = field.word("quote")?.takeIf { it.isNotBlank() && (source == null || source.contains(it)) }
            ?: return@mapValues JsonNull
        val value = field.word("value") ?: return@mapValues JsonNull
        if (key.startsWith("period_")) {
            val date = writtenDate(value) ?: return@mapValues JsonNull
            if (dateToken.findAll(quote).none { writtenDate(it.value) == date }) return@mapValues JsonNull
            return@mapValues quoted(JsonPrimitive(date), quote)
        }
        val number = value.toBigDecimalOrNull() ?: return@mapValues JsonNull
        val digits = dateToken.replace(quote, " ")
        if (numberToken.findAll(digits).none { it.value.replace(",", "").toBigDecimal().compareTo(number) == 0 }) return@mapValues JsonNull
        val hours = key.endsWith("_hours")
        val whole = units(value, if (hours) 60 else 100, if (hours) 400 else null) ?: return@mapValues JsonNull
        quoted(JsonPrimitive(whole), quote)
    }.toMutableMap()
    val start = (fields["period_start"] as? JsonObject)?.word("value")
    val end = (fields["period_end"] as? JsonObject)?.word("value")
    if (start != null && end != null && start > end) {
        fields["period_start"] = JsonNull
        fields["period_end"] = JsonNull
    }
    return JsonObject(fields.mapKeys { stubFields.getValue(it.key) })
}

fun typedStub(fields: Map<String, String>): JsonObject {
    val answer = buildJsonObject {
        for (key in stubFields.keys) {
            val text = fields[key]?.trim().orEmpty()
            val value = if (key.startsWith("period_")) {
                writtenDate(text)?.let(::JsonPrimitive)
            } else text.toBigDecimalOrNull()?.let(::JsonPrimitive)
            put(key, value?.let { quoted(it, text) } ?: JsonNull)
        }
    }
    return checkStub(answer)
}
