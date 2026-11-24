package com.midknightltd.countmyhours.logic

import kotlin.test.Test
import kotlin.test.assertEquals

// The white space class must match exactly what desktop Java's Unicode \s matches, on every character up to U+FFFF.
// The class is used because Android's regex engine rejects the inline U flag.
class WhitespaceTest {
    @Test
    fun theClassMatchesUnicodeWhiteSpaceOnEveryCharacter() {
        val unicode = Regex("""(?U)\s""")
        val wrong = (0..0xFFFF).map { it.toChar().toString() }
            .filter { unicode.matches(it) != whitespace.matches(it) }
            .map { "U+%04X".format(it[0].code) }
        assertEquals(emptyList(), wrong)
    }

    @Test
    fun aNameSplitByOtherWhiteSpaceIsStillRemoved() {
        assertEquals("Shift for  today", removeNames("Shift for Alex\u00A0Moore today", mapOf("own_name" to "Alex Moore")))
    }
}
