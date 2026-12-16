package io.github.yildizib.mirrorline.client.designsystem

/** A single follow-up action offered by a state, such as Try again or Open settings. */
data class FeedbackAction(
    val label: String,
    val onClick: () -> Unit,
)
