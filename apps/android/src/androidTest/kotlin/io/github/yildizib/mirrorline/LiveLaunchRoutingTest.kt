package io.github.yildizib.mirrorline

import android.content.Intent
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Rule
import org.junit.Test

// Live needs the host's real connections, so it is routed through the activity with the extra.
class LiveLaunchRoutingTest {
    @get:Rule
    val compose = createEmptyComposeRule()

    @Test
    fun liveShowsTheLocalAccount() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val intent = Intent(context, MainActivity::class.java).putExtra("local_registration", true)
        ActivityScenario.launch<MainActivity>(intent).use {
            compose.onNodeWithText("Local account test").assertIsDisplayed()
        }
    }
}
