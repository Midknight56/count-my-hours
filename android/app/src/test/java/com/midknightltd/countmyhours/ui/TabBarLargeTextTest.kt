package com.midknightltd.countmyhours.ui

import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.text.TextLayoutResult
import com.midknightltd.countmyhours.logic.TestShared
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * The board draws the four tabs two by two at 320 dp with a true 200% text size (Week, Stubs / Record, More), with every
 * label at full size: its 14 grows with the text, to 28 dp at 200%. At normal text the four sit on one row.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class TabBarLargeTextTest {
    @get:Rule val rule = createComposeRule()

    private fun bounds() = MainTab.entries.map { rule.onNode(hasText(it.title) and hasClickAction()).fetchSemanticsNode().boundsInRoot }

    @Test @Config(qualifiers = "w320dp-h640dp-xxhdpi", fontScale = 2f)
    fun theFourTabsAreTwoByTwoWithFullSizeLabelsAndNoBrokenWord() {
        TestShared.install()
        LinearFont.on(2f)
        try {
            rule.setContent { BottomBar(current = MainTab.Home, onSelect = {}) }
            val b = bounds()
            assertEquals(b[0].top, b[1].top, "Week and Stubs share a row")
            assertEquals(b[2].top, b[3].top, "Record and More share a row")
            assertTrue((b[2].top - b[0].bottom) / rule.density.density >= 11.5f, "the second pair is 12 dp under the first")
            for (tab in MainTab.entries) {
                val results = mutableListOf<TextLayoutResult>()
                rule.onAllNodes(hasText(tab.title), useUnmergedTree = true).fetchSemanticsNodes().first()
                    .config[SemanticsActions.GetTextLayoutResult].action?.invoke(results)
                val r = results.first()
                val density = r.layoutInput.density
                val drawn = with(density) { r.layoutInput.style.fontSize.toPx() } / density.density
                assertTrue(drawn >= 27.9f, "\"${tab.title}\" is drawn at $drawn dp, wanted 28")
                assertEquals(1, r.lineCount, "\"${tab.title}\" is on one line")
            }
        } finally { LinearFont.off() }
    }

    @Test @Config(qualifiers = "w320dp-h640dp-xxhdpi")
    fun atNormalTextTheFourTabsShareOneRow() {
        TestShared.install()
        rule.setContent { BottomBar(current = MainTab.Home, onSelect = {}) }
        assertEquals(1, bounds().map { it.top }.distinct().size)
    }
}
