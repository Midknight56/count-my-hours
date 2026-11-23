package com.midknightltd.countmyhours.ui

import com.midknightltd.countmyhours.logic.TestShared
import java.io.File
import kotlinx.serialization.json.*
import kotlin.test.*

class HoursStringKeysTest {
    @Test fun hoursScreensUseSharedWords() {
        val tableDir = File(TestShared.dir, "tables")
        fun parse(name: String) = Json.parseToJsonElement(File(tableDir, name).readText()).jsonObject
        val table = parse("strings.en.json") + parse("strings.domain.en.json")
        val folder = File(TestShared.dir.parentFile, "android/app/src/main/java/com/midknightltd/countmyhours/ui")
        val used = mutableSetOf<String>()
        for (file in folder.listFiles().orEmpty().filter { it.extension == "kt" }) {
            for (match in Regex("""\bS\("([\w.]+)"""").findAll(file.readText())) {
                assertTrue(match.groupValues[1] in table, "${file.name}: ${match.groupValues[1]}")
                used += match.groupValues[1]
            }
        }
        for (screen in 2..12) assertTrue("s${screen.toString().padStart(2, '0')}.title" in used)
        assertFalse(table.values.any { it.jsonPrimitive.content.contains("wage theft", ignoreCase = true) })
    }
}
