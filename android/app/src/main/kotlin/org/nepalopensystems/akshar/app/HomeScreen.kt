package org.nepalopensystems.akshar.app

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.animateColorAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.patrickgold.florisboard.R
import dev.patrickgold.florisboard.akshar
import dev.patrickgold.florisboard.app.FlorisPreferenceStore
import dev.patrickgold.florisboard.lib.util.InputMethodUtils
import dev.patrickgold.jetpref.datastore.model.PreferenceData
import dev.patrickgold.jetpref.datastore.model.observeAsState
import kotlinx.coroutines.launch
import org.nepalopensystems.akshar.voice.Download
import org.nepalopensystems.akshar.voice.MicrophoneActivity
import org.nepalopensystems.akshar.voice.VoiceDownload

/** Turning the keyboard on, a place to try it, and the few choices it has. */
@Composable
fun HomeScreen() {
    var credits by rememberSaveable { mutableStateOf(false) }
    BackHandler(credits) { credits = false }
    Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
        AnimatedContent(credits, label = "screen") { showCredits ->
            if (showCredits) CreditsScreen(back = { credits = false }) else Home(openCredits = { credits = true })
        }
    }
}

@Composable
private fun Home(openCredits: () -> Unit) {
    val context = LocalContext.current
    val turnedOn by InputMethodUtils.observeIsFlorisboardEnabled(foregroundOnly = true)
    val chosen by InputMethodUtils.observeIsFlorisboardSelected(foregroundOnly = true)
    var hears by remember { mutableStateOf(false) }
    LifecycleResumeEffect(Unit) {
        hears = context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED
        onPauseOrDispose { }
    }
    val prefs by FlorisPreferenceStore

    Box(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).safeDrawingPadding()) {
        Column(
            Modifier.align(Alignment.TopCenter).widthIn(max = 560.dp).padding(horizontal = 20.dp, vertical = 28.dp),
            verticalArrangement = Arrangement.spacedBy(20.dp),
        ) {
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(
                    stringResource(R.string.akshar__name),
                    Modifier.semantics { heading() },
                    style = MaterialTheme.typography.displaySmall,
                    fontWeight = FontWeight.Bold,
                    color = MaterialTheme.colorScheme.primary,
                )
                Text(
                    stringResource(R.string.akshar__about),
                    style = MaterialTheme.typography.bodyLarge,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            Card {
                Step(1, R.string.akshar__step_on, R.string.akshar__step_on_why, turnedOn, open = !turnedOn) {
                    InputMethodUtils.showImeEnablerActivity(context)
                }
                Line()
                Step(2, R.string.akshar__step_choose, R.string.akshar__step_choose_why, chosen, turnedOn && !chosen) {
                    InputMethodUtils.showImePicker(context)
                }
                Line()
                Step(3, R.string.akshar__step_voice, R.string.akshar__step_voice_why, hears, open = !hears) {
                    context.startActivity(Intent(context, MicrophoneActivity::class.java))
                }
            }
            Card { BetterVoice(context.akshar().value.voiceDownload) }
            OutlinedTextField(
                state = rememberTextFieldState(),
                modifier = Modifier.fillMaxWidth(),
                label = { Text(stringResource(R.string.akshar__try)) },
                placeholder = { Text(stringResource(R.string.akshar__try_hint)) },
                shape = RoundedCornerShape(16.dp),
            )
            Card {
                Choice(R.string.akshar__number_row, prefs.keyboard.numberRow)
                Line()
                Choice(R.string.akshar__vibrate, prefs.inputFeedback.hapticEnabled)
                Line()
                Choice(R.string.akshar__sound, prefs.inputFeedback.audioEnabled)
                Line()
                Choice(R.string.akshar__double_space, prefs.correction.doubleSpacePeriod)
            }
            Text(
                stringResource(R.string.akshar__private),
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Text(
                stringResource(R.string.akshar__credits),
                Modifier
                    .clip(RoundedCornerShape(8.dp))
                    .clickable(role = Role.Button, onClick = openCredits)
                    .padding(vertical = 12.dp),
                style = MaterialTheme.typography.titleMedium,
                color = MaterialTheme.colorScheme.primary,
            )
        }
    }
}

@Composable
private fun Card(content: @Composable () -> Unit) {
    Surface(color = MaterialTheme.colorScheme.surfaceContainer, shape = RoundedCornerShape(20.dp)) {
        Column { content() }
    }
}

@Composable
private fun Line() =
    HorizontalDivider(
        Modifier.padding(horizontal = 20.dp),
        color = MaterialTheme.colorScheme.outline.copy(alpha = 0.3f),
    )

@Composable
private fun Step(
    number: Int,
    title: Int,
    why: Int,
    done: Boolean,
    open: Boolean,
    onClick: () -> Unit,
) {
    val colors = MaterialTheme.colorScheme
    val mark by animateColorAsState(if (done) colors.primary else colors.primaryContainer, label = "mark")
    Row(
        Modifier.fillMaxWidth().clickable(enabled = open, role = Role.Button, onClick = onClick).padding(20.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Box(Modifier.size(36.dp).background(mark, CircleShape), contentAlignment = Alignment.Center) {
            if (done) {
                Icon(Icons.Rounded.Check, stringResource(R.string.akshar__done), tint = colors.onPrimary)
            } else {
                Text(
                    stringResource(NUMBERS[number - 1]),
                    color = colors.onPrimaryContainer,
                    fontWeight = FontWeight.Bold,
                )
            }
        }
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(stringResource(title), style = MaterialTheme.typography.titleMedium)
            Text(
                stringResource(why),
                style = MaterialTheme.typography.bodyMedium,
                color = colors.onSurfaceVariant,
            )
        }
    }
}

/** Offers the larger speech model, and shows how its download goes. */
@Composable
private fun BetterVoice(voice: VoiceDownload) {
    val now by remember(voice) { voice.watch() }.collectAsStateWithLifecycle(null)
    val coming = now as? Download.Coming
    Row(
        Modifier
            .fillMaxWidth()
            .clickable(enabled = now != null && now != Download.Ready && now != Download.Checking, role = Role.Button) {
                when (now) {
                    is Download.Coming -> voice.cancel()
                    Download.WaitingForWifi -> voice.start(mobileData = true)
                    else -> voice.start()
                }
            }.padding(20.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(stringResource(R.string.akshar__better_voice), style = MaterialTheme.typography.titleMedium)
            Text(
                when (now) {
                    null, Download.Missing -> stringResource(R.string.akshar__better_voice_get)
                    is Download.Coming -> stringResource(R.string.akshar__better_voice_coming, coming?.percent ?: 0)
                    Download.WaitingForWifi -> stringResource(R.string.akshar__better_voice_wifi)
                    Download.Checking -> stringResource(R.string.akshar__better_voice_checking)
                    Download.Ready -> stringResource(R.string.akshar__better_voice_ready)
                    Download.Failed -> stringResource(R.string.akshar__better_voice_failed)
                },
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            if (coming != null) {
                LinearProgressIndicator({ coming.percent / 100f }, Modifier.fillMaxWidth().padding(top = 8.dp))
            }
        }
        Icon(
            if (now == Download.Ready) Icons.Rounded.Check else Icons.Rounded.Download,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.primary,
        )
    }
}

@Composable
private fun Choice(
    title: Int,
    choice: PreferenceData<Boolean>,
) {
    val on by choice.observeAsState()
    val scope = rememberCoroutineScope()
    Row(
        Modifier
            .fillMaxWidth()
            .toggleable(on, role = Role.Switch) { scope.launch { choice.set(it) } }
            .padding(horizontal = 20.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(stringResource(title), Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge)
        Spacer(Modifier.size(12.dp).height(1.dp))
        Switch(checked = on, onCheckedChange = null)
    }
}

private val NUMBERS = listOf(R.string.akshar__one, R.string.akshar__two, R.string.akshar__three)
