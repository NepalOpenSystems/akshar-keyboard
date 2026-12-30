package org.nepalopensystems.akshar

import android.content.Context
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import org.nepalopensystems.akshar.engine.Engine
import org.nepalopensystems.akshar.typing.Converter
import org.nepalopensystems.akshar.voice.Dictation
import org.nepalopensystems.akshar.voice.VoiceDownload

/** What the keyboard and the app share. Each part opens once, off the main thread, when it is first needed. */
class Akshar(
    context: Context,
) {
    private val app = context.applicationContext
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    val engine =
        scope.async(start = CoroutineStart.LAZY) {
            app.assets.openFd("words.bin").use { words ->
                Engine(app.applicationInfo.sourceDir, words.startOffset.toULong(), words.declaredLength.toULong())
            }
        }

    val converter = scope.async(start = CoroutineStart.LAZY) { Converter(app.assets, threads = 2) }

    val voiceDownload by lazy { VoiceDownload(app) }

    val dictation by lazy { Dictation(app, engine, voiceDownload) }

    fun warmUp() {
        engine.start()
        converter.start()
    }
}
