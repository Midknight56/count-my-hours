package com.midknightltd.countmyhours.ui

import androidx.compose.runtime.Composable
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.buildAnnotatedString

/** A line whose [numbers] (times, hours) are drawn in the number face, the text colour, at body size; the words stay as they are. */
@Composable
fun figures(line: String, vararg numbers: String): AnnotatedString {
    val style = Type.money.toSpanStyle()
    return buildAnnotatedString {
        append(line)
        var from = 0
        for (number in numbers) {
            val at = line.indexOf(number, from)
            if (at < 0 || number.isEmpty()) continue
            addStyle(style, at, at + number.length)
            from = at + number.length
        }
    }
}
