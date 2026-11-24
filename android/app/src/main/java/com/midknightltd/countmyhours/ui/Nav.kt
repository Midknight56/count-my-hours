package com.midknightltd.countmyhours.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember

enum class MainTab(val key: String, val icon: String) {
    // Four tabs, as on the iPhone and the web. Home is the Week tab: its name stays so the shared frame tests still read it.
    Home("tab.week", "calendar_view_week"),
    Stubs("tab.stubs", "receipt_long"),
    Record("tab.record", "list_alt"),
    More("tab.more", "more_horiz");

    val title: String get() = S(key)
}

sealed interface Screen {
    data object Tour : Screen
    data object Setup : Screen
    data class Main(val tab: MainTab = MainTab.Home) : Screen
    data object GateScreen : Screen
    data class WhatGoesUpScreen(val ask: Boolean = false) : Screen
    data object LedgerScreen : Screen
    data object AboutScreen : Screen
    data object AddShift : Screen
    data class Shift(val id: String, val edit: Boolean = false) : Screen
    data object Schedule : Screen
    data object PayStubs : Screen
    data object StubCheck : Screen
    data class Verdict(val id: String) : Screen
    data class Note(val id: String) : Screen
    data object Record : Screen
    data object Rules : Screen
}

fun Screen.tab(): MainTab? = when (this) {
    is Screen.Main -> tab
    Screen.Tour, Screen.Setup -> null
    Screen.AddShift, is Screen.Shift, Screen.Schedule -> MainTab.Home
    Screen.PayStubs, Screen.StubCheck, is Screen.Verdict, is Screen.Note -> MainTab.Stubs
    Screen.Record -> MainTab.Record
    Screen.Rules -> MainTab.More
    Screen.GateScreen, is Screen.WhatGoesUpScreen, Screen.LedgerScreen, Screen.AboutScreen -> MainTab.More
}

class NavState(initial: Screen) {
    val current: MutableState<Screen> = mutableStateOf(initial)
    private val stack = mutableListOf<Screen>()

    fun to(screen: Screen) {
        stack.add(current.value)
        current.value = screen
    }

    fun back(): Boolean {
        if (stack.isNotEmpty()) {
            current.value = stack.removeAt(stack.size - 1)
            return true
        }
        return false
    }

    /**
     * Where the system Back goes: the screen before this one; with none, Home tab; on Home (and the first
     * run screens) null, so the system closes the app as on any Android app.
     */
    fun backTarget(): Screen? {
        if (stack.isNotEmpty()) return stack.last()
        val c = current.value
        if (c is Screen.Tour || c is Screen.Setup) return null
        if (c is Screen.Main && c.tab == MainTab.Home) return null
        return Screen.Main(MainTab.Home)
    }

    /** The system Back. True when the app took it. */
    fun systemBack(): Boolean {
        if (back()) return true
        val to = backTarget() ?: return false
        replace(to)
        return true
    }

    fun replaceTop(screen: Screen) {
        current.value = screen
    }

    fun replace(screen: Screen) {
        stack.clear()
        current.value = screen
    }
}

/**
 * The stack lives in [core] (navHolder) with the screen it started on, so an activity made again with the same start
 * opens on the screen it was on, not the first tab. A different start screen gets a new stack.
 */
@Composable
fun rememberNavState(initial: Screen = Screen.Main(MainTab.Home), core: com.midknightltd.countmyhours.data.Core? = null): NavState {
    return remember {
        val kept = core?.navHolder as? Pair<*, *>
        (kept?.takeIf { it.first == initial }?.second as? NavState) ?: NavState(initial).also { core?.navHolder = initial to it }
    }
}
