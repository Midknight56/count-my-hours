package com.midknightltd.countmyhours.ui

import androidx.compose.runtime.Composable
import com.midknightltd.countmyhours.logic.word
import com.midknightltd.hybridkit.guard.LeftOut
import kotlinx.serialization.json.JsonObject

@Composable
internal fun LeftOutRows(entries: List<LeftOut>, list: String, field: String) {
    for ((path, raw) in entries) {
        val index = path.removePrefix("/$list/").toIntOrNull()?.plus(1) ?: continue
        val name = (raw as? JsonObject)?.word(field)?.trim().orEmpty()
        ErrorLine(if (name.isEmpty()) S("common.left_out_row", "row" to index.toString())
            else S("common.left_out_named", "name" to displayWords(name)))
    }
}
