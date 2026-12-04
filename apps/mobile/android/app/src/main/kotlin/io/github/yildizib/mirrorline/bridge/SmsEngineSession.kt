package io.github.yildizib.mirrorline.bridge

/** Tracks the foreground SMS grant held by the currently attached engine. */
internal class SmsEngineSession(private val stop: (String) -> Unit) {
    private var current: Any? = null
    private var epoch: String? = null
    private var generation = 0L
    private var armed = false
    private val restarted = java.util.WeakHashMap<Any, Boolean>()

    fun attach(engine: Any) {
        if (current === engine) return
        withdraw()
        current = engine
        generation++
        armed = !restarted.containsKey(engine)
    }
    fun isCurrent(engine: Any) = current === engine
    fun generation() = generation

    fun start(engine: Any, expectedGeneration: Long, value: String, action: () -> Unit): Boolean {
        if (!isCurrent(engine) || !armed || generation != expectedGeneration) return false
        action()
        epoch = value
        return true
    }
    fun stopped(engine: Any, value: String) {
        if (isCurrent(engine) && epoch == value) epoch = null
    }
    fun restart(engine: Any) {
        restarted[engine] = true
        if (isCurrent(engine)) {
            armed = false
            generation++
            withdraw()
        }
    }
    fun detach(engine: Any) {
        if (!isCurrent(engine)) return
        withdraw()
        current = null
    }
    private fun withdraw() {
        val value = epoch ?: return
        epoch = null
        stop(value)
    }
}
