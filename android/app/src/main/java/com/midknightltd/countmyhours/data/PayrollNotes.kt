package com.midknightltd.countmyhours.data

private fun Core.sentPath(id: String): String? = hoursPrivateFile("note-sent-$id")

fun Core.payrollNoteSent(id: String): Boolean = sentPath(id)?.let { env.store.getFile(it) != null } == true

fun Core.markPayrollNoteSent(id: String): Boolean {
    if (stubRecords().none { it["id"] == kotlinx.serialization.json.JsonPrimitive(id) }) return false
    val path = sentPath(id) ?: return false
    return runCatching { env.store.putFile(path, byteArrayOf(1)) }.isSuccess
}

