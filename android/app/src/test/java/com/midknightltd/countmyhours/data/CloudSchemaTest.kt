package com.midknightltd.countmyhours.data

import com.midknightltd.countmyhours.logic.TestShared
import com.midknightltd.hybridkit.ai.answerSchemaFromText
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.assertEquals

/**
 * Every feature's answer schema must reach the cloud form. The engine turns it into the model's schema when it builds the
 * settings for a call; the old one threw on a "$ref" or a nullable "anyOf", so the call failed before anything was
 * sent (on a phone: shift lines "rejected", nothing from the cloud). The test fakes never run that step.
 */
@RunWith(RobolectricTestRunner::class)
class CloudSchemaTest {
    @Before fun setUp() = TestShared.install()

    @Test fun everyFeatureAnswerSchemaConvertsForTheCloud() {
        val schemas = AppFeatures.mapNotNull { feature -> feature.answerSchema?.let { feature.id to it } }
        assertEquals(5, schemas.size, "features with an answer schema: ${schemas.map { it.first }}")
        val failures = schemas.mapNotNull { (id, text) ->
            runCatching { answerSchemaFromText(text) }.exceptionOrNull()?.let { "$id: ${it.message}" }
        }
        assertEquals(emptyList<String>(), failures)
    }
}
