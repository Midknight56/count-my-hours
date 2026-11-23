package com.midknightltd.countmyhours.data

import com.midknightltd.countmyhours.logic.word
import kotlinx.serialization.json.JsonObject

internal fun revisionKey(parent: String, id: String) = "$parent/revisions/$id"

internal fun revisionsAt(rows: Map<String, JsonObject>, key: String): List<JsonObject> =
    rows.filterKeys { it.startsWith("$key/revisions/") }.values.sortedBy { it.word("at") }
