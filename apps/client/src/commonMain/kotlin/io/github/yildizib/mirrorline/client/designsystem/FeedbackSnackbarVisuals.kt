package io.github.yildizib.mirrorline.client.designsystem

import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarVisuals

/** A short result. The tone is shown by its icon: a check for success, info for neutral, a warning for attention. */
class FeedbackSnackbarVisuals(
    override val message: String,
    override val actionLabel: String? = null,
    val tone: StatusTone = StatusTone.Neutral,
    override val withDismissAction: Boolean = false,
    override val duration: SnackbarDuration = SnackbarDuration.Short,
) : SnackbarVisuals
