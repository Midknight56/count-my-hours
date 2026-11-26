package com.midknightltd.countmyhours.data

import com.midknightltd.hybridkit.ai.Feature
import com.midknightltd.hybridkit.ai.DeviceRetype
import com.midknightltd.hybridkit.ai.flatSchemaText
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

// A device read should return the manual fields promptly if the model stalls.
internal const val SHIFT_DEVICE_TIMEOUT_MS = 20_000L
/** One shift answered in about 90 tokens on the phone; this leaves room for two or three and stops a runaway. */
internal const val SHIFT_DEVICE_ANSWER_TOKENS = 256
/** A week of seven days is about 300 tokens; this leaves room for it and stops a runaway. */
internal const val SCHEDULE_DEVICE_ANSWER_TOKENS = 512
internal const val RULE_READER = "f4_rules"
internal const val PAYROLL_NOTE = "f5_note"

/** The answer schema as the cloud takes it: the kit inlines every ref, here and in schemas/domain_enums.json. */
private fun answerShape(id: String): String = flatSchemaText(featureSchema(id)) { Shared.text("schemas/$it") }

val AppFeatures: List<Feature>
    get() = listOf(
        Feature(SHIFT_READER, Mode.PREFER_ON_DEVICE, { emptyList() }, deviceTimeoutMs = SHIFT_DEVICE_TIMEOUT_MS,
            answerSchema = answerShape(SHIFT_READER), deviceAnswerTokens = SHIFT_DEVICE_ANSWER_TOKENS, temperature = 0f),
        Feature(SCHEDULE_READER, Mode.ONLY_ON_DEVICE, { emptyList() }, answerSchema = answerShape(SCHEDULE_READER),
            deviceAnswerTokens = SCHEDULE_DEVICE_ANSWER_TOKENS, temperature = 0f),
        Feature(STUB_READER, Mode.ONLY_ON_DEVICE, { emptyList() }, answerSchema = answerShape(STUB_READER)),
        Feature(RULE_READER, Mode.ONLY_IN_CLOUD, { emptyList() }, cloudTimeoutMs = 120_000, answerSchema = answerShape(RULE_READER)),
        Feature(PAYROLL_NOTE, Mode.PREFER_IN_CLOUD, { emptyList() }, answerSchema = answerShape(PAYROLL_NOTE)),
    ).map { feature ->
        if (feature.id !in hoursDeviceRepair) feature
        else feature.copy(deviceSalvage = true, deviceRetype = hoursRetypes[feature.id])
    }

/** One retype function per reader, kept, so two reads of [AppFeatures] give equal features. */
private val hoursRetypes: Map<String, DeviceRetype?> = hoursDeviceRepair.mapValues { (_, read) ->
    read?.let { { path: String, text: String, _: KitPrompt -> it(path, text) } }
}

const val MODEL_TEST = "model_test"

internal fun Core.registerModelTest() {
    // Every feature asks every time: no "Do not ask again", no saved yes.
    whatGoesUp.canRememberFor = { false }
    router.register(Feature(MODEL_TEST, Mode.ONLY_ON_DEVICE, { config.models("cloud_models_light") }))
}

/** The shift read as the phone model takes it, put back after a cloud read changed it. */
internal fun Core.useShiftOnPhone() = router.register(AppFeatures.first { it.id == SHIFT_READER })

internal fun Core.enableHoursCloud(id: String) {
    val feature = AppFeatures.first { it.id == id }
    if (feature.mode != Mode.ONLY_ON_DEVICE) {
        // The cloud model keeps its own temperature: only the phone model's shift read is set to 0.
        router.register(feature.copy(cloudModels = { config.models(modelKeyOf(id)) }, temperature = null))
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
