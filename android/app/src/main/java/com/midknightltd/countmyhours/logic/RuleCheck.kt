package com.midknightltd.countmyhours.logic

import java.text.Normalizer
import kotlinx.serialization.json.*

internal val privateNameFields = setOf("own_name", "employer_name", "name_on_schedule")
private val whitespace = Regex("""(?U)\s+""")
private fun nfkc(text: String) = Normalizer.normalize(text, Normalizer.Form.NFKC)
private fun normalized(text: String) = nfkc(text).trim().replace(whitespace, " ").lowercase()

internal fun removeNames(line: String, private: Map<String, String>): String {
    var clean = nfkc(line)
    for (name in private.filterKeys { it in privateNameFields }.values.filter { it.isNotBlank() }.sortedByDescending { it.length }) {
        val pattern = nfkc(name).trim().split(whitespace).joinToString("""(?U)\s+""", transform = Regex::escape)
        clean = Regex(pattern, RegexOption.IGNORE_CASE).replace(clean, "")
    }
    return clean
}

internal fun containsPrivate(text: String, private: Map<String, String>): Boolean {
    val clean = normalized(text)
    return private.values.any { it.isNotBlank() && clean.contains(normalized(it)) }
}

fun rulesCloudBody(text: String, private: Map<String, String>): String? =
    text.takeIf { it.isNotBlank() && !containsPrivate(it, private) }

fun checkRules(text: String, answer: JsonObject): List<JsonObject> {
    val topics = Shared.json("schemas/domain_enums.json").getValue("\$defs").jsonObject
        .getValue("topic").jsonObject.getValue("enum").jsonArray.map { it.jsonPrimitive.content }
    return answer.objects("cards").mapNotNull { row ->
        val quote = row.word("quote") ?: return@mapNotNull null
        if (row.word("topic") in topics && quote.isNotBlank() && text.contains(quote))
            JsonObject(row.filterKeys { it == "topic" || it == "quote" }) else null
    }
}
