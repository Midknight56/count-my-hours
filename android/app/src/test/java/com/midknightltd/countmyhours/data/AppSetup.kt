package com.midknightltd.countmyhours.data

import androidx.compose.ui.test.junit4.ComposeContentTestRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import com.midknightltd.countmyhours.ui.S

internal object AppSetup {
    val homeHeading get() = S("s03.title")

    fun completeSetup(rule: ComposeContentTestRule): String {
        val name = "My shifts"
        rule.onNodeWithContentDescription(S("setup.name")).performTextInput(name)
        rule.onNodeWithContentDescription(S("s02.rate")).performScrollTo().performTextInput("15.75")
        rule.onNodeWithText(S("s02.start")).performScrollTo().performClick()
        rule.onNodeWithTag("home-screen").assertExists()
        return name
    }
}
