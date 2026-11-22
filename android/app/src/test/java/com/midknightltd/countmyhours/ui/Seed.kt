package com.midknightltd.countmyhours.ui

import com.midknightltd.countmyhours.data.Core
import com.midknightltd.countmyhours.data.createWorkspace
import kotlin.test.assertTrue

object Seed {
    fun workspace(core: Core, name: String = "Phone workspace") {
        assertTrue(core.createWorkspace(name))
    }
}
