package com.arcadelabs.bifrost

import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.plugin.common.EventChannel

/**
 * Pushes server console output and status to Dart over the
 * `bifrost/local_runtime/events` EventChannel.
 *
 * Dart listens while a server is active (see `ServerMonitor`) and passes the
 * console offset it has already read as `{"lastTotalRead": n}`. A background
 * thread then reads the native console buffer in-process every
 * [CONSOLE_INTERVAL_MS] and sends an event only when there is something new:
 *
 *  - `{"type": "console", "output", "totalWritten", "reset"}` for new lines
 *  - `{"type": "status", ...getServerStatus()}` when the state or message
 *    changes, and at least every [STATUS_INTERVAL_MS] (memory usage)
 *
 * Reading the buffer here is cheap; what it replaces is two platform-channel
 * round trips per second from Dart, even when nothing had changed.
 */
class RuntimeEventStreamer(
    private val runtime: LocalRuntimeManager,
) : EventChannel.StreamHandler {

    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    private var worker: Thread? = null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        stopWorker()
        val startOffset = ((arguments as? Map<*, *>)?.get("lastTotalRead") as? Number)?.toLong() ?: 0L
        val thread = Thread { pump(startOffset, events) }
        thread.name = "bifrost-runtime-events"
        thread.isDaemon = true
        worker = thread
        thread.start()
    }

    override fun onCancel(arguments: Any?) {
        stopWorker()
    }

    private fun stopWorker() {
        val thread = worker ?: return
        worker = null
        thread.interrupt()
    }

    private fun pump(startOffset: Long, events: EventChannel.EventSink) {
        val self = Thread.currentThread()
        var offset = startOffset
        var lastState: String? = null
        var lastMessage: String? = null
        var lastStatusAt = 0L

        try {
            while (worker === self && !self.isInterrupted) {
                val console = runtime.getServerConsoleOutput(offset)
                val output = console["output"] as String
                val total = console["totalWritten"] as Long
                val reset = console["reset"] as Boolean
                if (output.isNotEmpty() || reset || total < offset) {
                    offset = total
                    emit(self, events, mapOf(
                        "type" to "console",
                        "output" to output,
                        "totalWritten" to total,
                        "reset" to reset,
                    ))
                } else {
                    offset = total
                }

                val now = System.currentTimeMillis()
                val status = runtime.getServerStatus()
                val state = status["state"] as String?
                val message = status["lastMessage"] as String?
                if (state != lastState || message != lastMessage ||
                    now - lastStatusAt >= STATUS_INTERVAL_MS
                ) {
                    lastState = state
                    lastMessage = message
                    lastStatusAt = now
                    emit(self, events, HashMap(status).apply { put("type", "status") })
                }

                Thread.sleep(CONSOLE_INTERVAL_MS)
            }
        } catch (_: InterruptedException) {
            // Cancelled.
        } catch (error: Throwable) {
            Log.e(TAG, "Runtime event stream failed", error)
            mainHandler.post {
                if (worker === self) {
                    events.error("stream_failed", error.localizedMessage, null)
                }
            }
        }
    }

    /** EventSink must be called on the main thread, and only while listening. */
    private fun emit(self: Thread, events: EventChannel.EventSink, event: Map<String, Any?>) {
        mainHandler.post {
            if (worker === self) {
                events.success(event)
            }
        }
    }

    companion object {
        private const val TAG = "bifrost-runtime-events"
        const val CHANNEL = "bifrost/local_runtime/events"
        private const val CONSOLE_INTERVAL_MS = 250L
        private const val STATUS_INTERVAL_MS = 2000L
    }
}
