package com.midknightltd.countmyhours.logic

import com.midknightltd.hybridkit.guard.ValueReaders
import java.math.RoundingMode
import kotlinx.serialization.json.*

private const val MONTH = """(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:tember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\.?"""
private const val DAY = """\d{1,2}(?:st|nd|rd|th)?"""
private val dateToken = Regex("""\b(?:\d{4}[-/]\d{1,2}[-/]\d{1,2}|\d{1,2}[-/]\d{1,2}[-/]\d{4}|$MONTH\s+$DAY,?\s+\d{4}|$DAY\s+$MONTH,?\s+\d{4})\b""", RegexOption.IGNORE_CASE)
private val stubNumbers by lazy { Shared.json("tables/stub_numbers.json") }
private val numberToken by lazy { Regex(stubNumbers.word("number")!!) }
private val multiplierSuffix by lazy { Regex(stubNumbers.word("multiplierSuffix")!!, RegexOption.IGNORE_CASE) }
private val premium by lazy { Regex(stubNumbers.word("premium")!!, RegexOption.IGNORE_CASE) }
private val slashDate = Regex("""\d{1,4}/\d{1,2}(?:/\d{1,4})?""")
private val damagedDecimal = Regex("""^[a-z]?\.[a-z0-9]""", RegexOption.IGNORE_CASE)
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

private fun numbers(text: String, device: Boolean): Sequence<MatchResult> =
    numberToken.findAll(dateToken.replace(text) { " ".repeat(it.value.length) })
        .filterNot {
            val tail = text.substring(it.range.last + 1)
            multiplierSuffix.containsMatchIn(tail) || device && damagedDecimal.containsMatchIn(tail)
        }

private fun numberWords(quote: String, source: String?, value: java.math.BigDecimal, rate: Boolean, device: Boolean): String? {
    fun matches(token: String) = token.replace(",", "").toBigDecimal().compareTo(value) == 0
    fun allowed(text: String) = !rate || !premium.containsMatchIn(text)
    fun holds(text: String) = allowed(text) && numbers(text, device).any { matches(it.value) }
    if (source == null) return quote.takeIf(::holds)
    if (!holds(quote)) {
        if (numberToken.findAll(quote).any { matches(it.value) }) return null
        return wordsFor(quote, source, ::holds) { numbers(it, device).count() }
    }
    // Check the whole pasted line so a cropped quote cannot hide a suffix or a premium label.
    return quote.takeIf {
        numbers(source, device).any { token ->
            val offset = token.range.first
            val earliest = (token.range.last + 1 - quote.length).coerceAtLeast(0)
            if (!matches(token.value) || source.indexOf(quote, earliest) !in 0..offset) return@any false
            if (!rate) return@any true
            val nextLine = source.indexOf('\n', offset).takeIf { it >= 0 } ?: source.length
            allowed(source.substring(source.lastIndexOf('\n', offset) + 1, nextLine))
        }
    }
}

fun checkStub(answer: JsonObject, source: String? = null, device: Boolean = false): JsonObject {
    val fields = stubFields.mapValues { (key, _) ->
        val field = answer.shape(key) ?: return@mapValues JsonNull
        val quote = field.word("quote")?.takeIf { it.isNotBlank() && (source == null || source.contains(it)) }
            ?: return@mapValues JsonNull
        val value = field.word("value") ?: return@mapValues JsonNull
        if (key.startsWith("period_")) {
            val evidence = source ?: quote
            fun read(text: String) = if (device && slashDate.matches(text.trim())) ValueReaders.date(text, evidence)
                else writtenDate(text)
            val date = read(value)
            if (date != null) {
                val words = wordsFor(quote, source, { text -> dateToken.findAll(text).any { read(it.value) == date } },
                    { dateToken.findAll(it).count() })
                if (words != null) return@mapValues quoted(JsonPrimitive(date), words)
            }
            val ranged = if (device && !slashDate.matches(value.trim())) datedByRange(evidence, quote, value, key == "period_start") else null
            return@mapValues if (ranged != null) quoted(JsonPrimitive(ranged), quote) else JsonNull
        }
        val number = value.toBigDecimalOrNull() ?: return@mapValues JsonNull
        val words = numberWords(quote, source, number, key == "rate", device) ?: return@mapValues JsonNull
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
