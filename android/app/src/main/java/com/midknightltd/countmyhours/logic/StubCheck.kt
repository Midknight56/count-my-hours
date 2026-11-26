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

private val lineBreak = Regex("""\r?\n""")

/**
 * The words used for a value: the quote when it holds the value. A model may quote only the label ("Regular"); in
 * pasted text the value must then be the only one of its kind on the one line that holds the label, and that line is
 * shown. A photo has no text to look along.
 */
private fun wordsFor(quote: String, source: String?, holds: (String) -> Boolean, count: (String) -> Int): String? {
    if (holds(quote)) return quote
    val line = source?.split(lineBreak)?.filter { quote in it }?.singleOrNull()?.trim() ?: return null
    return line.takeIf { it.isNotEmpty() && count(it) == 1 && holds(it) }
}

fun checkStub(answer: JsonObject, source: String? = null): JsonObject {
    val fields = stubFields.mapValues { (key, _) ->
        val field = answer.shape(key) ?: return@mapValues JsonNull
        val quote = field.word("quote")?.takeIf { it.isNotBlank() && (source == null || source.contains(it)) }
            ?: return@mapValues JsonNull
        val value = field.word("value") ?: return@mapValues JsonNull
        if (key.startsWith("period_")) {
            val date = writtenDate(value) ?: return@mapValues JsonNull
            val words = wordsFor(quote, source, { text -> dateToken.findAll(text).any { writtenDate(it.value) == date } },
                { dateToken.findAll(it).count() }) ?: return@mapValues JsonNull
            return@mapValues quoted(JsonPrimitive(date), words)
        }
        val number = value.toBigDecimalOrNull() ?: return@mapValues JsonNull
        fun numbers(text: String) = numberToken.findAll(dateToken.replace(text, " "))
        val words = wordsFor(quote, source,
            { text -> numbers(text).any { it.value.replace(",", "").toBigDecimal().compareTo(number) == 0 } },
            { numbers(it).count() }) ?: return@mapValues JsonNull
        val hours = key.endsWith("_hours")
        val whole = units(value, if (hours) 60 else 100, if (hours) 400 else null) ?: return@mapValues JsonNull
        quoted(JsonPrimitive(whole), words)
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
