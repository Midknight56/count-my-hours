package com.midknightltd.countmyhours.logic

import android.content.Context
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.pdmodel.PDPage
import com.tom_roush.pdfbox.pdmodel.PDPageContentStream
import com.tom_roush.pdfbox.pdmodel.common.PDRectangle
import com.tom_roush.pdfbox.pdmodel.font.PDType0Font
import java.io.ByteArrayOutputStream
import kotlinx.serialization.json.*

private val columns = listOf("id", "date", "start", "end", "break", "source", "entered", "planned", "note", "struck", "field", "old", "new", "changed")
private val revisionLabels = mapOf("unpaid_break_min" to "break")
private val formula = Regex("""^\s*[=+\-@]|^[\t\r\n]""")

fun recordFieldLabel(field: String): String = hoursText("s11.col_${revisionLabels[field] ?: field}")

fun recordValue(value: JsonElement?): String {
    val item = value as? JsonPrimitive ?: return ""
    if (item.isString) return item.content
    return when (item.booleanOrNull) {
        true -> hoursText("s11.yes")
        false -> hoursText("s11.no")
        null -> item.contentOrNull.orEmpty()
    }
}

private fun sourceLabel(shift: JsonObject): String = hoursText("s11.source_${shift.word("source")}")

private fun csvCell(value: String): String {
    val safe = if (formula.containsMatchIn(value)) "'$value" else value
    return "\"" + safe.replace("\"", "\"\"") + "\""
}

fun buildCsv(records: List<ShiftRecord>): String {
    val rows = buildList {
        add(columns.map(::recordFieldLabel))
        for ((shift, revisions) in records) {
            add(listOf("id", "date", "start", "end", "unpaid_break_min").map { recordValue(shift[it]) } +
                sourceLabel(shift) + listOf("entered_at", "planned", "note", "struck").map { recordValue(shift[it]) } + List(4) { "" })
            for (change in revisions) {
                add(listOf(recordValue(change["target"])) + List(9) { "" } +
                    recordFieldLabel(change.word("field").orEmpty()) + listOf("old", "new", "at").map { recordValue(change[it]) })
            }
        }
    }
    return rows.joinToString("\r\n", postfix = "\r\n") { it.joinToString(",", transform = ::csvCell) }
}

fun buildPdf(context: Context, records: List<ShiftRecord>): ByteArray {
    val lines = buildList {
        add(hoursText("s11.title"))
        if (records.isEmpty()) add(hoursText("s11.empty"))
        for ((shift, revisions) in records) {
            add("")
            add(recordFieldLabel("date") + "  " + recordValue(shift["date"]))
            add(recordFieldLabel("start") + "  " + recordValue(shift["start"]))
            add(recordFieldLabel("end") + "  " + recordValue(shift["end"]))
            for (field in listOf("id", "unpaid_break_min", "entered_at", "planned", "note", "struck")) {
                val key = if (field == "entered_at") "entered" else field
                add(recordFieldLabel(key) + ": " + recordValue(shift[field]))
            }
            add(recordFieldLabel("source") + ": " + sourceLabel(shift))
            for (change in revisions) {
                add(recordFieldLabel(change.word("field").orEmpty()) + "  " +
                    hoursText("range", "start" to recordValue(change["old"]), "end" to recordValue(change["new"])))
                add(recordFieldLabel("changed") + ": " + recordValue(change["at"]))
            }
        }
    }
    PDFBoxResourceLoader.init(context.applicationContext)
    return PDDocument().use { document ->
        val font = context.assets.open("com/tom_roush/pdfbox/resources/ttf/LiberationSans-Regular.ttf").use {
            PDType0Font.load(document, it, true)
        }
        val size = 11f
        val margin = 44f
        val width = PDRectangle.LETTER.width - 2 * margin
        val glyphs = mutableMapOf<Int, Pair<String, Float>>()
        fun glyph(code: Int) = glyphs.getOrPut(code) {
            val text = String(Character.toChars(code))
            val safe = when {
                Character.isISOControl(code) -> " "
                runCatching { font.encode(text) }.isSuccess -> text
                else -> "□"
            }
            safe to (font.getStringWidth(safe) / 1000f * size)
        }
        val wrapped = lines.flatMap { line ->
            line.lines().flatMap { paragraph ->
                buildList {
                    val row = StringBuilder()
                    var used = 0f
                    paragraph.codePoints().forEach { code ->
                        val (text, advance) = glyph(code)
                        if (used + advance > width && row.isNotEmpty()) {
                            add(row.toString())
                            row.clear()
                            used = 0f
                        }
                        row.append(text)
                        used += advance
                    }
                    add(row.toString())
                }
            }
        }
        for (part in wrapped.chunked(46)) {
            val page = PDPage(PDRectangle.LETTER)
            document.addPage(page)
            PDPageContentStream(document, page).use { stream ->
                stream.beginText()
                stream.setFont(font, size)
                stream.setLeading(15f)
                stream.newLineAtOffset(margin, page.mediaBox.height - margin)
                part.forEach { line ->
                    if (line.isNotEmpty()) stream.showText(line)
                    stream.newLine()
                }
                stream.endText()
            }
        }
        ByteArrayOutputStream().also(document::save).toByteArray()
    }
}
