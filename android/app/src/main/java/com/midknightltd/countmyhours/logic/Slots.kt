package com.midknightltd.countmyhours.logic

import kotlinx.serialization.json.*

private val slots = setOf("NAME", "EMPLOYER", "PERIOD", "HOURS_LOGGED", "HOURS_PAID", "GAP_HOURS", "GAP_MONEY")
private val token = Regex("""\{\{([A-Z_]+)\}\}""")
private val forbiddenNote = Regex("""\p{N}|[{}]|\b(?:wage\s+theft|illegal(?:ly)?|broke\s+the\s+law)\b""", RegexOption.IGNORE_CASE)
private val spaces = whitespace
// h, hr, hrs, hour or hours, in any letter case.
private const val UNIT = "[Hh](?:[Oo][Uu][Rr][Ss]?|[Rr][Ss]?)?"
// An hours slot with the unit words beside it, or else any slot.
private val filledSlot = Regex(
    """(?:\b(?:""" + UNIT + """)\b[ \t]+)?\{\{(HOURS_LOGGED|HOURS_PAID|GAP_HOURS)\}\}((?:[ \t]*-?[ \t]*\b(?:""" + UNIT +
        """)\b)*)|\{\{([A-Z_]+)\}\}""",
)
private val wordsAfter = Regex("""[ \t]*-?[ \t]*(?:""" + UNIT + ")")
private val ownUnit = Regex("""\s*(?:""" + UNIT + ")" + "\$")

/** With no employer saved, the note names none: "at X" goes, and a greeting stays a greeting. */
private fun dropEmployer(text: String) = text
    .replace(Regex("""\{\{EMPLOYER\}\}['’]s"""), "the")
    .replace(Regex("""[ \t]+(?:at|with|from|for|of)[ \t]+\{\{EMPLOYER\}\}""", RegexOption.IGNORE_CASE), "")
    .replace(Regex("""\bDear[ \t]+\{\{EMPLOYER\}\}(?=\s*(?:[,:!]|\z))"""), "Hello")
    .replace(Regex("""^\{\{EMPLOYER\}\}[ \t]*""", RegexOption.MULTILINE), "")
    .replace(Regex("""[ \t]*\{\{EMPLOYER\}\}"""), "")

fun checkNote(note: JsonObject): Boolean {
    val subject = note.word("subject")?.takeIf { it.isNotBlank() } ?: return false
    val body = note.word("body")?.takeIf { it.isNotBlank() } ?: return false
    val both = "$subject\n$body"
    return !forbiddenNote.containsMatchIn(token.replace(both, "")) &&
        both.trim().split(spaces).size < 120 && token.findAll(both).map { it.groupValues[1] }.toSet() == slots
}

fun noteExportable(subject: String, body: String): Boolean =
    subject.isNotBlank() && body.isNotBlank() && (subject + body).none { it == '{' || it == '}' }

fun fillNote(template: JsonObject, values: Map<String, String>): JsonObject? {
    if (!checkNote(template)) return null
    fun fill(key: String): String {
        val raw = template.word(key).orEmpty()
        val text = if (values["EMPLOYER"].isNullOrBlank()) dropEmployer(raw) else raw
        return filledSlot.replace(text) { hit ->
            val hoursSlot = hit.groups[1]?.value
            val slot = hoursSlot ?: hit.groupValues[3]
            val value = values[slot]?.takeIf(String::isNotBlank) ?: return@replace hit.value
            if (hoursSlot == null || hit.value == "{{$slot}}") return@replace value
            // A unit word stands beside the number, so the number drops its own and the unit is said once.
            val number = ownUnit.replace(value, "")
            val said = wordsAfter.findAll(hit.groups[2]?.value.orEmpty()).map { it.value }.toList()
            if (said.isEmpty()) hit.value.substringBefore("{{") + number
            else number + said.maxBy { word -> word.count { it.isLetter() } }
        }
    }
    val subject = fill("subject")
    val body = fill("body")
    if (!noteExportable(subject, body)) return null
    return buildJsonObject { put("subject", subject); put("body", body) }
}

fun builtinNote(): JsonObject = buildJsonObject {
    put("subject", hoursText("s10.builtin_subject"))
    put("body", hoursText("s10.builtin_body"))
}

fun noteCloudBody(kind: String, tone: String): JsonObject? {
    if (kind !in setOf("short", "over") || tone != "polite") return null
    return buildJsonObject { put("kind", kind); put("tone", tone) }
}
