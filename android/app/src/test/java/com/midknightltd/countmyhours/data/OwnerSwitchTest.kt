package com.midknightltd.countmyhours.data

import com.midknightltd.hybridkit.queue.CloudJob
import com.midknightltd.hybridkit.queue.JobStatus

import com.midknightltd.countmyhours.debug.DebugWorld
import com.midknightltd.countmyhours.logic.TestShared
import com.midknightltd.countmyhours.ui.Seed
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlinx.coroutines.test.runTest
import kotlin.test.*

@RunWith(RobolectricTestRunner::class)
class OwnerSwitchTest {
    @Before fun setUp() = TestShared.install()

    @Test fun anotherOwnerCannotSeeOrSendTheFirstOwnersWorkspaceOrJobs() = runTest {
        val w = DebugWorld(backgroundScope, signedIn = true)
        w.core.start()
        Seed.workspace(w.core, "Owner A")
        w.core.syncNow()
        w.account.acceptWrites = false
        assertTrue(w.core.renameWorkspace("Private edit"))
        w.core.answerEligibility(true, "US")
        assertTrue(w.core.savePrivate { it.copy(ruleCardSources = mapOf("cards/card-a" to "device")) })
        w.env.jobStore.put(CloudJob("job-a", "task", JobStatus.WAITING, payload = "data", deviceId = "dev", createdAt = 1, updatedAt = 1))
        w.core.signOutAccount()
        w.account.acceptWrites = true
        w.account.signInAs("uid-b")
        w.core.syncNow()
        assertNull(w.core.workspace.value.record)
        assertTrue(w.core.workspace.value.unsynced.isEmpty())
        assertNull(w.core.privateData.value.consent?.currentCountry)
        assertTrue(w.core.privateData.value.ruleCardSources.isEmpty())
        assertTrue(w.env.jobStore.all().isEmpty())
        assertTrue(w.account.written.keys.none { it.startsWith("users/uid-b/") })

        w.core.signOutAccount()
        w.account.signInAs("uid-test")
        w.core.syncNow()
        assertEquals("Private edit", w.core.workspace.value.record?.name)
        assertEquals("US", w.core.privateData.value.consent?.currentCountry)
        assertEquals(mapOf("cards/card-a" to "device"), w.core.privateData.value.ruleCardSources)
        assertEquals(listOf("job-a"), w.env.jobStore.all().map { it.id })
        assertTrue(w.core.workspace.value.unsynced.isEmpty())
    }

}
