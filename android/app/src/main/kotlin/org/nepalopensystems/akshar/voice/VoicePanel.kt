package org.nepalopensystems.akshar.voice

import android.content.Intent
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material.icons.rounded.Stop
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.patrickgold.florisboard.R
import dev.patrickgold.florisboard.akshar
import dev.patrickgold.florisboard.editorInstance
import dev.patrickgold.florisboard.ime.ImeUiMode
import dev.patrickgold.florisboard.ime.keyboard.FlorisImeSizing
import dev.patrickgold.florisboard.keyboardManager
import org.florisboard.lib.compose.stringRes
import org.nepalopensystems.akshar.app.AksharActivity
import org.nepalopensystems.akshar.bar.BarButton
import org.nepalopensystems.akshar.bar.Look
import org.nepalopensystems.akshar.bar.rememberLook

/** Takes the place of the keys while someone speaks. */
@Composable
fun VoicePanel() {
    val context = LocalContext.current
    val akshar by context.akshar()
    val editor by context.editorInstance()
    val keyboard by context.keyboardManager()
    val hearing by akshar.dictation.state.collectAsState()
    val look = rememberLook()
    val better = remember { akshar.voiceDownload.model() != null }

    fun leave() {
        keyboard.activeState.imeUiMode = ImeUiMode.TEXT
    }

    fun listen() =
        akshar.dictation.start { text ->
            editor.commitSpeech(text)
            leave()
        }

    DisposableEffect(Unit) {
        listen()
        onDispose { akshar.dictation.cancel() }
    }

    Column(Modifier.fillMaxWidth().height(FlorisImeSizing.imeUiHeight())) {
        Row(Modifier.fillMaxWidth().height(FlorisImeSizing.smartbarHeight).padding(horizontal = 6.dp)) {
            Box(Modifier.weight(1f).fillMaxHeight(), contentAlignment = Alignment.CenterStart) {
                if (!better) {
                    BasicText(
                        stringRes(R.string.akshar__better_voice_offer),
                        Modifier
                            .clip(RoundedCornerShape(16.dp))
                            .clickable(role = Role.Button) {
                                leave()
                                context.startActivity(
                                    Intent(context, AksharActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                                )
                            }.padding(horizontal = 12.dp, vertical = 8.dp),
                        style = TextStyle(color = look.accent, fontSize = 14.sp, fontWeight = FontWeight.SemiBold),
                    )
                }
            }
            BarButton(label = stringRes(R.string.akshar__voice_cancel), onClick = ::leave) {
                Icon(Icons.Rounded.Close, contentDescription = null, tint = look.text)
            }
        }
        Words(hearing, look, Modifier.weight(1f))
        Box(Modifier.fillMaxWidth().height(116.dp), contentAlignment = Alignment.Center) {
            when ((hearing as? Hearing.Failed)?.why) {
                Hearing.Why.NOT_ALLOWED -> {
                    AllowButton(look) {
                        context.startActivity(
                            Intent(context, MicrophoneActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                        )
                    }
                }

                null -> {
                    MicrophoneButton(hearing, look, akshar.dictation::stop)
                }

                else -> {
                    MicrophoneButton(hearing, look, ::listen)
                }
            }
        }
    }
}

@Composable
private fun Words(
    hearing: Hearing,
    look: Look,
    modifier: Modifier,
) {
    val text =
        when (hearing) {
            is Hearing.On -> hearing.text
            is Hearing.Finishing -> hearing.text
            else -> ""
        }
    val hint =
        when (hearing) {
            is Hearing.Failed -> {
                when (hearing.why) {
                    Hearing.Why.NOT_ALLOWED -> R.string.akshar__voice_not_allowed
                    Hearing.Why.NO_MICROPHONE -> R.string.akshar__voice_no_microphone
                    Hearing.Why.NOTHING_HEARD -> R.string.akshar__voice_nothing_heard
                }
            }

            else -> {
                R.string.akshar__voice_listening
            }
        }
    val scroll = rememberScrollState()
    LaunchedEffect(text) { scroll.animateScrollTo(scroll.maxValue) }
    Box(
        modifier.fillMaxWidth().verticalScroll(scroll).padding(horizontal = 24.dp),
        contentAlignment = Alignment.Center,
    ) {
        BasicText(
            text.ifEmpty { stringRes(hint) },
            modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
            style =
                TextStyle(
                    color = if (text.isEmpty()) look.faint else look.text,
                    fontSize = if (text.isEmpty()) 17.sp else 22.sp,
                    lineHeight = 32.sp,
                    textAlign = TextAlign.Center,
                ),
        )
    }
}

/** Rings that follow the voice. They are only scaled and faded, so the graphics chip does the work. */
@Composable
private fun MicrophoneButton(
    hearing: Hearing,
    look: Look,
    onClick: () -> Unit,
) {
    val on = hearing is Hearing.On
    val level by animateFloatAsState(
        targetValue = (hearing as? Hearing.On)?.level ?: 0f,
        animationSpec = spring(dampingRatio = 0.6f, stiffness = Spring.StiffnessLow),
        label = "level",
    )
    val breath by rememberInfiniteTransition(label = "breath").animateFloat(
        initialValue = 0f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(tween(1400), RepeatMode.Reverse),
        label = "breath",
    )
    val label = stringRes(if (on) R.string.akshar__voice_done else R.string.akshar__voice_again)
    Box(contentAlignment = Alignment.Center) {
        for (ring in 1..2) {
            Box(
                Modifier
                    .size(68.dp)
                    .graphicsLayer {
                        val size = 1f + ring * (0.08f + 0.06f * breath + 0.22f * level)
                        scaleX = size
                        scaleY = size
                        alpha = if (on) 0.22f / ring else 0f
                    }.background(look.accent, CircleShape),
            )
        }
        Box(
            Modifier
                .size(68.dp)
                .clip(CircleShape)
                .background(if (hearing is Hearing.Finishing) look.faint else look.accent)
                .clickable(enabled = hearing !is Hearing.Finishing, role = Role.Button, onClick = onClick)
                .semantics { contentDescription = label },
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                if (on) Icons.Rounded.Stop else Icons.Rounded.Mic,
                contentDescription = null,
                tint = look.onAccent,
                modifier = Modifier.size(32.dp),
            )
        }
    }
}

@Composable
private fun AllowButton(
    look: Look,
    onClick: () -> Unit,
) {
    Box(
        Modifier
            .clip(RoundedCornerShape(24.dp))
            .background(look.accent)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 24.dp, vertical = 14.dp),
    ) {
        BasicText(
            stringRes(R.string.akshar__voice_allow),
            style = TextStyle(color = look.onAccent, fontSize = 16.sp, fontWeight = FontWeight.SemiBold),
        )
    }
}
