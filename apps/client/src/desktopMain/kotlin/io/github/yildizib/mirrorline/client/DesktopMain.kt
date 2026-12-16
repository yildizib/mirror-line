package io.github.yildizib.mirrorline.client

import androidx.compose.ui.window.Window
import androidx.compose.ui.window.application

fun main(args: Array<String>) =
    application {
        val showPilot = "--design-pilot" in args
        Window(onCloseRequest = ::exitApplication, title = if (showPilot) "MirrorLine Design Pilot" else "MirrorLine") {
            if (showPilot) DesignPilot() else MirrorLineApp()
        }
    }
