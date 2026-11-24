package com.midknightltd.countmyhours.ui

import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithText
import com.midknightltd.countmyhours.data.RULE_READER
import com.midknightltd.countmyhours.debug.DebugWorld
import com.midknightltd.countmyhours.logic.TestShared
import com.midknightltd.hybridkit.queue.CloudJob
import com.midknightltd.hybridkit.queue.JobStatus
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

// A rule page job that waits while there is signal is waiting for the cloud (a busy or slow model), not for signal:
// the line says "Waiting for the cloud." and keeps "Saved until you are online." for when there is no signal. Before,
// the offline words showed while Online.
@RunWith(RobolectricTestRunner::class)
class RuleJobLineTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun install() = TestShared.install()
    @After fun close() = scope.cancel()

    @Test fun aWaitingRuleJobSaysWaitingForTheCloudOnlineAndSavedUntilOnlineWithNoSignal() {
        val world = DebugWorld(scope, online = true)
        Seed.workspace(world.core)
        val ws = world.core.workspace.value.record!!.id
        runBlocking {
            world.core.env.jobStore.put(CloudJob(id = "rule-1", kind = RULE_READER, status = JobStatus.WAITING,
                lastError = "server_busy", payloadRef = "work/hours/$ws/rule-1", nextTryAt = Long.MAX_VALUE))
        }
        rule.setContent { CountMyHoursApp(world.core, Screen.Rules) }
        rule.waitUntil(5_000) { rule.onAllNodesWithText(CLOUD).fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithText(OFFLINE).assertDoesNotExist()
        world.setOnline(false)
        rule.waitUntil(5_000) { rule.onAllNodesWithText(OFFLINE).fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithText(OFFLINE).assertIsDisplayed()
        rule.onNodeWithText(CLOUD).assertDoesNotExist()
    }
}

private const val CLOUD = "Waiting for the cloud."
private const val OFFLINE = "Saved until you are online."
