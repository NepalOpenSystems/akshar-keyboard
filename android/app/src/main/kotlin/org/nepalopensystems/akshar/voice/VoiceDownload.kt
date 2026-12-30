package org.nepalopensystems.akshar.voice

import android.app.DownloadManager
import android.content.Context
import android.net.ConnectivityManager
import android.os.UserManager
import android.util.Log
import androidx.core.content.edit
import androidx.core.net.toUri
import dev.patrickgold.florisboard.R
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.io.File
import java.io.IOException
import java.security.MessageDigest

sealed interface Download {
    data object Missing : Download

    data class Coming(
        val percent: Int,
    ) : Download

    data object WaitingForWifi : Download

    data object Checking : Download

    data object Ready : Download

    data object Failed : Download
}

/**
 * Brings the larger speech model to the phone, once and only when asked. Android does the downloading, so it goes on
 * when the app is closed and after the connection was lost.
 */
class VoiceDownload(
    private val context: Context,
) {
    private val manager = context.getSystemService(DownloadManager::class.java)
    private val network = context.getSystemService(ConnectivityManager::class.java)
    private val file = File(context.noBackupFilesDir, NAME)
    private val arrived get() = context.getExternalFilesDir(null)?.let { File(it, NAME) }
    private val notes get() = context.getSharedPreferences("voice_download", Context.MODE_PRIVATE)
    private val checking = Mutex()

    /** The model, if it is here and whole. */
    fun model(): File? = file.takeIf { it.isFile }

    /** Follows the download for as long as someone looks. */
    fun watch(): Flow<Download> =
        flow {
            while (true) {
                var now = look()
                if (now == Download.Checking) {
                    emit(now)
                    now = settle()
                }
                emit(now)
                delay(LOOK_EVERY)
            }
        }.distinctUntilChanged().flowOn(Dispatchers.IO)

    /** Starts again from nothing if a download was already on its way. */
    fun start(mobileData: Boolean = false) {
        cancel()
        try {
            val request =
                DownloadManager
                    .Request(URL.toUri())
                    .setTitle(context.getString(R.string.akshar__better_voice))
                    .setAllowedOverMetered(mobileData)
                    .setDestinationInExternalFilesDir(context, null, NAME)
            notes.edit { putLong(ID, manager.enqueue(request)).putBoolean(MOBILE_DATA, mobileData) }
        } catch (problem: RuntimeException) {
            // Android's download app can be switched off, and the storage can be missing.
            Log.w("Akshar", "The download could not start", problem)
            notes.edit { putBoolean(FAILED, true) }
        }
    }

    fun cancel() {
        val id = notes.getLong(ID, NONE)
        if (id != NONE) manager.remove(id)
        arrived?.delete()
        notes.edit { clear() }
    }

    /** Checks a download that arrived, and puts it in its place. Does nothing if none did. */
    suspend fun settle(): Download =
        checking.withLock {
            // Before the phone is first unlocked its storage cannot be read.
            if (!context.getSystemService(UserManager::class.java).isUserUnlocked) return Download.Missing
            val now = look()
            if (now != Download.Checking) return now
            val from = arrived
            val part = File(context.noBackupFilesDir, "$NAME.part")
            val whole =
                try {
                    from != null && copy(from, part) == SHA256 && part.renameTo(file)
                } catch (problem: IOException) {
                    Log.w("Akshar", "The download could not be kept", problem)
                    false
                }
            part.delete()
            cancel()
            if (!whole) notes.edit { putBoolean(FAILED, true) }
            look()
        }

    private fun look(): Download {
        if (file.isFile) return Download.Ready
        val without = if (notes.getBoolean(FAILED, false)) Download.Failed else Download.Missing
        val id = notes.getLong(ID, NONE)
        if (id == NONE) return without
        return manager.query(DownloadManager.Query().setFilterById(id))?.use { row ->
            // Someone removed it in Android's own list.
            if (!row.moveToFirst()) return without

            fun number(column: String) = row.getLong(row.getColumnIndexOrThrow(column))
            when (number(DownloadManager.COLUMN_STATUS).toInt()) {
                DownloadManager.STATUS_SUCCESSFUL -> {
                    Download.Checking
                }

                DownloadManager.STATUS_FAILED -> {
                    Download.Failed
                }

                // Android does not tell what a download waits for.
                DownloadManager.STATUS_PENDING, DownloadManager.STATUS_PAUSED -> {
                    val waits = !notes.getBoolean(MOBILE_DATA, false) && network.isActiveNetworkMetered
                    if (waits) {
                        Download.WaitingForWifi
                    } else {
                        coming(
                            number(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR),
                        )
                    }
                }

                else -> {
                    coming(number(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR))
                }
            }
        } ?: without
    }

    private fun coming(bytes: Long) = Download.Coming((bytes * 100 / BYTES).toInt().coerceIn(0, 100))

    /** Copies a file, and gives the SHA-256 of what was written. */
    private fun copy(
        from: File,
        to: File,
    ): String {
        val digest = MessageDigest.getInstance("SHA-256")
        from.inputStream().use { input ->
            to.outputStream().use { output ->
                val buffer = ByteArray(1 shl 16)
                while (true) {
                    val read = input.read(buffer)
                    if (read < 0) break
                    digest.update(buffer, 0, read)
                    output.write(buffer, 0, read)
                }
            }
        }
        return digest.digest().toHexString()
    }

    companion object {
        /** `models/make.py` makes the file. A new one needs a new name, so that phones fetch it. */
        private const val NAME = "recording-1.onnx"
        const val URL = "https://github.com/NepalOpenSystems/akshar-keyboard/releases/download/voice-1/$NAME"
        private const val SHA256 = "3ebd70159542d075e4915502fff2dd67651c369080a9eae5f92749a090fd2ebd"
        private const val BYTES = 185_990_043L
        private const val ID = "id"
        private const val FAILED = "failed"
        private const val MOBILE_DATA = "mobile_data"
        private const val NONE = -1L
        private const val LOOK_EVERY = 500L
    }
}
