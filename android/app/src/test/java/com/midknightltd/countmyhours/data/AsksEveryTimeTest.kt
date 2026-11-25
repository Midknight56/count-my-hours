package com.midknightltd.countmyhours.data

import com.midknightltd.countmyhours.debug.DebugWorld
import com.midknightltd.countmyhours.logic.TestShared
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import org.junit.After
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.assertEquals

/**
 * Every Count My Hours feature asks every time: What goes up offers no
 * "Do not ask again" and no saved yes counts.
 */
@RunWith(RobolectricTestRunner::class)
class AsksEveryTimeTest {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() = TestShared.install()
    @After fun tearDown() = scope.cancel()

    @Test fun noSendingFeatureMayBeRemembered() {
        val core = DebugWorld(scope).core
        kotlinx.coroutines.runBlocking { core.start() }
        val features = core.router.featureIds()
        assertEquals(6, features.size, "registered: $features")
        features.forEach { core.whatGoesUp.setSkip(it, true) }
        val remembered = features.filter { core.whatGoesUp.canRemember(it) || core.whatGoesUp.skipFor(it) }
        assertEquals(emptyList<String>(), remembered)
    }
}
