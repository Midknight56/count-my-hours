package com.midknightltd.countmyhours.ui

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Density
import com.midknightltd.countmyhours.logic.TestShared
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.test.assertTrue

/** Two buttons share a line while their words fit; they stack, full width, when a word would split. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(qualifiers = "w320dp-h568dp-xxhdpi")
class ButtonPairTest {
    @get:Rule val rule = createComposeRule()

    @Before fun setUp() = TestShared.install()
    @After fun tearDown() = LinearFont.off()

    private fun show(scale: Float, one: String, two: String) {
        LinearFont.on(scale)
        rule.setContent {
            val d = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(d.density, scale)) {
                ProvideAppPalette {
                    ProvideHead {
                        ButtonPair {
                            ActionButton(text = one, primary = true, modifier = Modifier.testTag("one"), onClick = {})
                            ActionButton(text = two, primary = false, modifier = Modifier.testTag("two"), onClick = {})
                        }
                    }
                }
            }
        }
        rule.waitForIdle()
    }

    private fun box(tag: String) = rule.onNodeWithTag(tag).fetchSemanticsNode().boundsInRoot

    @Test fun shortWordsShareALine() {
        show(1f, "Send", "Not now")
        val a = box("one")
        val b = box("two")
        assertTrue(a.top == b.top && b.left > a.right, "side by side: $a $b")
        assertTrue(kotlin.math.abs(a.width - b.width) <= 1f, "each takes half: $a $b")
    }

    @Test fun longWordsAtLargeTextStackFullWidth() {
        show(2f, "Use this version", "Use account version")
        val a = box("one")
        val b = box("two")
        val whole = rule.density.density * 320
        assertTrue(b.top >= a.bottom, "one under the other: $a $b")
        assertTrue(a.width >= whole - 1f && b.width >= whole - 1f, "full width: $a $b of $whole")
    }
}
