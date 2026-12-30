package org.nepalopensystems.akshar.voice

import android.Manifest
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.os.SystemClock
import android.provider.Settings
import androidx.activity.ComponentActivity
import androidx.activity.result.contract.ActivityResultContracts.RequestPermission
import dev.patrickgold.florisboard.akshar

/** Asks for the microphone, because only an activity can. */
class MicrophoneActivity : ComponentActivity() {
    private var askedAt = 0L

    private val ask =
        registerForActivityResult(RequestPermission()) { allowed ->
            // After two refusals Android answers at once without asking. Then only its settings page can help.
            if (!allowed && SystemClock.elapsedRealtime() - askedAt < AT_ONCE) {
                startActivity(
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null)),
                )
            }
            if (allowed) akshar().value.dictation.expect()
            finish()
        }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState != null) return
        askedAt = SystemClock.elapsedRealtime()
        ask.launch(Manifest.permission.RECORD_AUDIO)
    }

    private companion object {
        const val AT_ONCE = 400L
    }
}
