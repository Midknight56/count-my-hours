package com.midknightltd.countmyhours.data

import com.midknightltd.countmyhours.debug.DebugWorld
import com.midknightltd.countmyhours.logic.TestShared
import com.midknightltd.hybridkit.ai.KitPrompt
import com.midknightltd.hybridkit.ai.ModelReply
import com.midknightltd.hybridkit.ai.RunResult
import com.midknightltd.hybridkit.core.Side
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.assertEquals
import kotlin.test.assertNull

@RunWith(RobolectricTestRunner::class)
class HoursAnswerTest {
    private val list = """[{"topic":"breaks","quote":"Take a 30-minute lunch break."}]"""
    private val wrapped = """{"cards":$list}"""
    private val expected = Json.parseToJsonElement(wrapped).jsonObject

    @Before fun setUp() = TestShared.install()

    @Test fun wrapsBareRuleCards() = runTest {
        assertEquals(expected, read(backgroundScope, list).data)
    }

    @Test fun wrapsFencedRuleCardsWithWordsAroundTheFence() = runTest {
        assertEquals(expected, read(backgroundScope, "Here it is:\n```json\n$list\n```\nDone.").data)
    }

    @Test fun readsFencedObjectAfterAnIntroduction() = runTest {
        assertEquals(expected, read(backgroundScope, "Here it is:\n```json\n$wrapped\n```").data)
    }

    @Test fun refusesWrappedRuleCardsWithAnUnknownTopic() = runTest {
        val invalid = wrapped.replace("\"breaks\"", "\"unknown\"")
        assertNull(read(backgroundScope, invalid).data)
    }

    private suspend fun read(scope: CoroutineScope, text: String): HoursAnswer {
        val core = DebugWorld(scope).core
        return core.checkedHours(RULE_READER, KitPrompt("Take a 30-minute lunch break."), Side.CLOUD, { true }) {
            RunResult.Ok(ModelReply(text, text, Side.CLOUD, null, 0, null, 1))
        }
    }
}
