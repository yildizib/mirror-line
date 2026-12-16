package io.github.yildizib.mirrorline.client.designsystem

import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarVisuals

/** A short result. The tone is shown by its icon: a check for success, info for neutral, a warning for attention. */
class FeedbackSnackbarVisuals(
    override val message: String,
    override val actionLabel: String? = null,
    val tone: StatusTone = StatusTone.Neutral,
    override val duration: SnackbarDuration = SnackbarDuration.Short,
) : SnackbarVisuals {
    /** Feedback snackbars have no dismiss action; the message clears on its own duration. */
    override val withDismissAction: Boolean
        get() = false
}
