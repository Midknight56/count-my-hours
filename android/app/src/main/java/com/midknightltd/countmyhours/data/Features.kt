package com.midknightltd.countmyhours.data

import com.midknightltd.hybridkit.ai.Feature
import com.midknightltd.hybridkit.ai.KitPrompt
import com.midknightltd.hybridkit.ai.RunResult
import com.midknightltd.hybridkit.core.FailureKind
import com.midknightltd.hybridkit.core.Mode
import com.midknightltd.hybridkit.core.Side
import com.midknightltd.hybridkit.preview.Decision
import com.midknightltd.hybridkit.preview.Payload
import com.midknightltd.hybridkit.preview.PersonalDataLeak
import com.midknightltd.countmyhours.logic.Shared
import kotlinx.serialization.json.*

internal const val SHIFT_READER = "f1_shift"
// A device read should return the manual fields promptly if the model stalls.
internal const val SHIFT_DEVICE_TIMEOUT_MS = 20_000L
internal const val SCHEDULE_READER = "f2_schedule"
internal const val STUB_READER = "f3_stub"
internal const val RULE_READER = "f4_rules"
internal const val PAYROLL_NOTE = "f5_note"

internal fun featureSchema(id: String) = "ai/$id.schema.json"

private fun answerShape(id: String): String {
    fun inline(item: JsonElement): JsonElement = when (item) {
        is JsonArray -> JsonArray(item.map(::inline))
        is JsonObject -> {
            val ref = (item["\$ref"] as? JsonPrimitive)?.content
            if (ref != null && ref.startsWith("../domain_enums.json#/")) {
                val node = ref.substringAfter("#/").split('/').fold(Shared.element("schemas/domain_enums.json")) { value, part ->
                    value.jsonObject.getValue(part)
                }
                inline(node)
            } else JsonObject(item.filterKeys { it != "\$schema" && it != "\$id" }.mapValues { inline(it.value) })
        }
        else -> item
    }
    return inline(Shared.element("schemas/${featureSchema(id)}")).toString()
}

val AppFeatures: List<Feature>
    get() = listOf(
        Feature(SHIFT_READER, Mode.PREFER_ON_DEVICE, { emptyList() }, deviceTimeoutMs = SHIFT_DEVICE_TIMEOUT_MS,
            answerSchema = answerShape(SHIFT_READER)),
        Feature(SCHEDULE_READER, Mode.ONLY_ON_DEVICE, { emptyList() }, answerSchema = answerShape(SCHEDULE_READER)),
        Feature(STUB_READER, Mode.ONLY_ON_DEVICE, { emptyList() }, answerSchema = answerShape(STUB_READER)),
        Feature(RULE_READER, Mode.ONLY_IN_CLOUD, { emptyList() }, cloudTimeoutMs = 120_000, answerSchema = answerShape(RULE_READER)),
        Feature(PAYROLL_NOTE, Mode.PREFER_IN_CLOUD, { emptyList() }, answerSchema = answerShape(PAYROLL_NOTE)),
    )

const val MODEL_TEST = "model_test"

internal fun Core.registerModelTest() {
    router.register(Feature(MODEL_TEST, Mode.ONLY_ON_DEVICE, { config.models("cloud_models_light") }))
}

internal fun Core.enableHoursCloud(id: String) {
    val feature = AppFeatures.first { it.id == id }
    if (feature.mode != Mode.ONLY_ON_DEVICE) {
        router.register(feature.copy(cloudModels = { config.models(modelKeyOf(id)) }))
    }
}

fun featureCode(id: String): String = id

fun Core.cloudOpen(): Boolean = config.cloudOn(cloudHelpPasses())

fun Core.grantText(feature: String) {
    savePrivate { private ->
        val consent = private.consent ?: Consent(updatedAt = now())
        private.copy(consent = consent.copy(textFeatures = (consent.textFeatures + feature).distinct(), updatedAt = now()))
    }
}

sealed interface TryOut {
    data class Answer(val text: String, val side: Side, val ms: Long) : TryOut
    data class Error(val kind: FailureKind) : TryOut
}

private fun RunResult<String>.toTryOut(): TryOut = when (this) {
    is RunResult.Ok -> TryOut.Answer(reply.text, reply.side, reply.ms)
    is RunResult.Failed -> TryOut.Error(failure.kind)
}

suspend fun Core.tryDevice(promptText: String): TryOut =
    router.text(MODEL_TEST, KitPrompt(promptText), Side.DEVICE).toTryOut()

suspend fun Core.tryCloud(promptText: String): TryOut? {
    if (!cloudOpen() || !online) return null
    val decision = try {
        whatGoesUp.ask(Payload(MODEL_TEST, promptText), alwaysAsk = true)
    } catch (_: PersonalDataLeak) {
        return null
    }
    if (decision != Decision.SEND || !cloudOpen() || !online) return null
    return router.text(MODEL_TEST, KitPrompt(promptText), Side.CLOUD).toTryOut()
}

fun Core.modelKeyOf(feature: String): String =
    if ((runCatching { router.feature(feature).cloudTimeoutMs }.getOrNull() ?: 0L) >= 120_000L)
        "cloud_models_heavy"
    else "cloud_models_light"
