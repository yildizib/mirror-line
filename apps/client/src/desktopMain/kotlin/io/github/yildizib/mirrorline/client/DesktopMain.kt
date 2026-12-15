package io.github.yildizib.mirrorline.client

import androidx.compose.ui.window.Window
import androidx.compose.ui.window.application

fun main() =
    application {
        Window(onCloseRequest = ::exitApplication, title = "MirrorLine") {
            MirrorLineApp()
        }
    }
