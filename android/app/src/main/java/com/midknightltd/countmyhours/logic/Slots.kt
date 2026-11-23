package com.midknightltd.countmyhours.logic

import kotlinx.serialization.json.*

private val slots = setOf("NAME", "EMPLOYER", "PERIOD", "HOURS_LOGGED", "HOURS_PAID", "GAP_HOURS", "GAP_MONEY")
private val token = Regex("""\{\{([A-Z_]+)\}\}""")
private val forbiddenNote = Regex("""\p{N}|[{}]|\b(?:wage\s+theft|illegal(?:ly)?|broke\s+the\s+law)\b""", RegexOption.IGNORE_CASE)
private val spaces = Regex("""(?U)\s+""")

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
    fun fill(key: String) = token.replace(template.word(key).orEmpty()) {
        values[it.groupValues[1]]?.takeIf(String::isNotBlank) ?: it.value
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
