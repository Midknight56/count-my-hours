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
private val baseRateLabel by lazy { Regex(stubNumbers.word("baseRateLabel")!!, RegexOption.IGNORE_CASE) }
private val overtimeLabel by lazy { Regex(stubNumbers.word("overtimeLabel")!!, RegexOption.IGNORE_CASE) }
private val regularLabel by lazy { Regex(stubNumbers.word("regularLabel")!!, RegexOption.IGNORE_CASE) }
private val grossLabel by lazy { stubNumbers.word("grossLabel")!! }
private val yearToDate by lazy { stubNumbers.word("yearToDate")!! }
private val labelledGross by lazy {
    val number = numberToken.pattern
    Regex("""(?:($yearToDate)[ \t:.-]*)?$grossLabel[ \t]*(?:\(?($yearToDate)\)?[ \t]*)?""" +
        """(?:(?:came[ \t]+to|is|was)[ \t]+|[:=][ \t]*)?[\x24€£]?[ \t]*($number)(?![a-z])""",
        RegexOption.IGNORE_CASE)
}
private val trailingYearToDate by lazy {
    Regex("""^[ \t]*(?:\([ \t]*$yearToDate[ \t]*\)|$yearToDate(?![ \t:.-]*$grossLabel))""", RegexOption.IGNORE_CASE)
}
private val slashDate = Regex("""\d{1,4}/\d{1,2}(?:/\d{1,4})?""")
private val damagedDecimal = Regex("""^[a-z]?\.[a-z0-9]""", RegexOption.IGNORE_CASE)
private val decimalComma = Regex("""\d+,\d{2}""")
private val rateWord = Regex(
    """(?<![\p{L}\p{N}_])(?:rate|hourly|per[ \t]+hour|taux|tarifa|rte)(?![\p{L}\p{N}_])|/hr(?![\p{L}\p{N}_])|@""",
    RegexOption.IGNORE_CASE,
)
private val quoteParts = Regex(
    """(\p{L}):?[ \t]+(?=(?:[\x24\u20AC\u00A3][ \t]*)?\d|$MONTH[ \t]+\d)|[ \t]+|[.*+?^${'$'}{}()|\[\]\\]""",
    RegexOption.IGNORE_CASE,
)
val stubFields = linkedMapOf("period_start" to "period_start", "period_end" to "period_end",
    "regular_hours" to "regular_minutes", "overtime_hours" to "overtime_minutes", "rate" to "rate_cents", "gross" to "gross_cents")

private fun stubNumber(token: String) =
    (if (decimalComma.matches(token)) token.replace(',', '.') else token.replace(",", "")).toBigDecimal()

private fun conflictingGross(text: String): Boolean = labelledGross.findAll(text)
    .filter { it.groups[1] == null && it.groups[2] == null &&
        !trailingYearToDate.containsMatchIn(text.substring(it.range.last + 1)) }
    .map { stubNumber(it.groupValues[3]).stripTrailingZeros() }
    .distinct().take(2).count() > 1

fun units(value: String?, scale: Int, max: Int? = null): Int? {
    val number = value?.trim()?.toBigDecimalOrNull() ?: return null
    if (number.signum() < 0 || max != null && number > max.toBigDecimal()) return null
    return runCatching { (number * scale.toBigDecimal()).setScale(0, RoundingMode.HALF_UP).intValueExact() }.getOrNull()
}

private fun quoted(value: JsonPrimitive, quote: String) = buildJsonObject { put("value", value); put("quote", quote) }

private fun quoteFor(quote: String?, source: String?): String? {
    if (quote.isNullOrBlank()) return null
    if (source == null || quote in source) return quote
    // Only a colon joining a label to an amount or date is optional.
    val pattern = quoteParts.replace(quote) { part ->
        val labelEnd = part.groups[1]?.value
        when {
            labelEnd != null -> labelEnd + """:?[ \t]+"""
            part.value.first() in " \t" -> """[ \t]+"""
            else -> "\\" + part.value
        }
    }
    return Regex(pattern, RegexOption.IGNORE_CASE).find(source)?.value
}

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

private fun numberMatches(text: String) = numberToken.findAll(dateToken.replace(text) { " ".repeat(it.value.length) })

private fun numbers(text: String, device: Boolean): Sequence<MatchResult> =
    numberMatches(text)
        .filterNot {
            val tail = text.substring(it.range.last + 1)
            multiplierSuffix.containsMatchIn(tail) || device && damagedDecimal.containsMatchIn(tail)
        }

private val fieldSeparator = Regex("[\n|;]")

private fun premiumRate(text: String, token: MatchResult): Boolean {
    val before = text.substring(0, token.range.first).split(fieldSeparator).last()
    val after = text.substring(token.range.last + 1).split(fieldSeparator, limit = 2).first()
    val earlier = numberMatches(before).toList()
    val previous = earlier.lastOrNull()
    val label = before.substring(previous?.let { it.range.last + 1 } ?: 0)
    fun isPremium(words: String) = premium.containsMatchIn(words) || overtimeLabel.containsMatchIn(words)
    // A premium label before the next amount belongs to that amount.
    if (isPremium(label) || numberMatches(after).none() && isPremium(after)) return true
    if (previous == null || baseRateLabel.containsMatchIn(label)) return false
    // An hourly amount can share the label on the hours immediately before it.
    val prior = earlier.getOrNull(earlier.lastIndex - 1)
    return isPremium(before.substring(prior?.let { it.range.last + 1 } ?: 0, previous.range.first))
}

private fun hasRateEvidence(quote: String, source: String, first: Int, last: Int): Boolean {
    if (rateWord.containsMatchIn(quote)) return true
    var start = source.indexOf(quote, first)
    while (start in 0..last) {
        // Keep the extra characters only to check word boundaries at the edges of the window.
        val before = source.substring((start - 9).coerceAtLeast(0), start).substringAfterLast('\n').substringAfterLast('\r')
        val windowStart = (before.length - 8).coerceAtLeast(0)
        if (before.substring(windowStart).contains(" at ", ignoreCase = true)) return true
        if (rateWord.findAll(before + quote.first()).any { it.range.first >= windowStart && it.range.last < before.length }) {
            return true
        }
        start = source.indexOf(quote, start + 1)
    }
    return false
}

private fun numberWords(quote: String, source: String?, value: java.math.BigDecimal, rate: Boolean, device: Boolean): String? {
    fun matches(token: String) = stubNumber(token).compareTo(value) == 0
    fun allowed(text: String) = !rate || !premium.containsMatchIn(text)
    fun holds(text: String) = numbers(text, device).any {
        matches(it.value) && if (device && rate) !premiumRate(text, it) else allowed(text)
    }
    // Typed fields also use this path, with no source text and device off.
    if (source == null) return quote.takeIf { holds(it) && (!rate || !device || rateWord.containsMatchIn(it)) }
    if (!holds(quote)) {
        if (numberToken.findAll(quote).any { matches(it.value) }) return null
        if (rate && !hasRateEvidence(quote, source, 0, source.length)) return null
        return wordsFor(quote, source, ::holds) { numbers(it, device).count() }
    }
    // Check the amount in the source so a cropped quote cannot hide its suffix or label.
    return quote.takeIf {
        numbers(source, device).any { token ->
            val offset = token.range.first
            val earliest = (token.range.last + 1 - quote.length).coerceAtLeast(0)
            if (!matches(token.value)) return@any false
            val start = source.indexOf(quote, earliest)
            if (start !in 0..offset) return@any false
            if (!rate) return@any true
            if (!hasRateEvidence(quote, source, start, offset)) return@any false
            if (device) return@any !premiumRate(source, token)
            val nextLine = source.indexOf('\n', offset).takeIf { it >= 0 } ?: source.length
            allowed(source.substring(source.lastIndexOf('\n', offset) + 1, nextLine))
        }
    }
}

fun checkStub(answer: JsonObject, source: String? = null, device: Boolean = false): JsonObject {
    val slash = if (device) slashPeriod(listOf("period_start", "period_end").map { key ->
        val field = answer.shape(key)
        val date = field?.word("value")
        val quote = quoteFor(field?.word("quote"), source)
        if (date == null || quote == null) null else PeriodEndpoint(date, quote)
    }, source) else null
    val fields = stubFields.mapValues { (key, _) ->
        if (slash != null && key.startsWith("period_")) {
            val index = if (key == "period_start") 0 else 1
            return@mapValues slash[index]?.let { quoted(JsonPrimitive(it.value), it.quote) } ?: JsonNull
        }
        val field = answer.shape(key) ?: return@mapValues JsonNull
        val quote = quoteFor(field.word("quote"), source) ?: return@mapValues JsonNull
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
        if (device) {
            val hasOvertime = overtimeLabel.containsMatchIn(words)
            if (key == "overtime_hours" && !hasOvertime) return@mapValues JsonNull
            if (key == "regular_hours" && hasOvertime && !regularLabel.containsMatchIn(words)) return@mapValues JsonNull
            if (key == "rate" && hasOvertime && !baseRateLabel.containsMatchIn(words)) return@mapValues JsonNull
            if (key == "gross" && source != null && conflictingGross(source)) return@mapValues JsonNull
        }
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
    fun keptUnits(key: String) = (fields[key] as? JsonObject)?.word("value")?.toLongOrNull()
    val rate = keptUnits("rate")
    val regularMinutes = keptUnits("regular_hours")
    val gross = keptUnits("gross")
    if (rate != null && regularMinutes != null && gross != null && rate * regularMinutes > gross * 60) {
        fields["rate"] = JsonNull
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
