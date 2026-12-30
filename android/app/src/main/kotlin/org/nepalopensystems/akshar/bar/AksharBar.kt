package org.nepalopensystems.akshar.bar

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material3.Icon
import androidx.compose.material3.ripple
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.patrickgold.florisboard.FlorisImeService
import dev.patrickgold.florisboard.R
import dev.patrickgold.florisboard.ime.core.Subtype
import dev.patrickgold.florisboard.ime.keyboard.FlorisImeSizing
import dev.patrickgold.florisboard.ime.keyboard.KeyboardMode
import dev.patrickgold.florisboard.ime.nlp.NlpInlineAutofill
import dev.patrickgold.florisboard.ime.nlp.SuggestionCandidate
import dev.patrickgold.florisboard.ime.smartbar.InlineSuggestionsUi
import dev.patrickgold.florisboard.ime.text.key.KeyVariation
import dev.patrickgold.florisboard.ime.text.keyboard.TextKeyData
import dev.patrickgold.florisboard.keyboardManager
import dev.patrickgold.florisboard.nlpManager
import dev.patrickgold.florisboard.subtypeManager
import org.florisboard.lib.android.AndroidVersion
import org.florisboard.lib.compose.stringRes

/** The row above the keys: the language, the suggestions and the microphone. */
@Composable
fun AksharBar() {
    val context = LocalContext.current
    val keyboard by context.keyboardManager()
    val state by keyboard.activeState.collectAsState()
    val inline by NlpInlineAutofill.suggestions.collectAsState()
    val look = rememberLook()

    // A password or a number has no words.
    val wordy =
        state.keyVariation != KeyVariation.PASSWORD &&
            state.keyboardMode !in setOf(KeyboardMode.NUMERIC, KeyboardMode.PHONE, KeyboardMode.PHONE2)

    Row(
        modifier =
            Modifier
                .fillMaxWidth()
                .height(FlorisImeSizing.smartbarHeight)
                .padding(horizontal = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (wordy) LanguageSwitch(look) else Spacer(Modifier.size(BUTTON))
        Box(Modifier.weight(1f).fillMaxHeight().padding(horizontal = 4.dp)) {
            if (AndroidVersion.ATLEAST_API30_R && inline.isNotEmpty()) {
                InlineSuggestionsUi(inline)
            } else if (wordy) {
                Suggestions(look)
            }
        }
        if (wordy) {
            BarButton(
                label = stringRes(R.string.akshar__voice),
                onClick = {
                    FlorisImeService.inputFeedbackController()?.keyPress()
                    keyboard.inputEventDispatcher.sendDownUp(TextKeyData.VOICE_INPUT)
                },
            ) {
                Icon(Icons.Rounded.Mic, contentDescription = null, tint = look.accent, modifier = Modifier.size(24.dp))
            }
        } else {
            Spacer(Modifier.size(BUTTON))
        }
    }
}

/** A round button that is easy to hit. */
@Composable
fun BarButton(
    label: String,
    onClick: () -> Unit,
    content: @Composable () -> Unit,
) {
    Box(
        modifier =
            Modifier
                .size(BUTTON)
                .clip(CircleShape)
                .clickable(onClickLabel = label, role = Role.Button, onClick = onClick)
                .semantics { contentDescription = label },
        contentAlignment = Alignment.Center,
    ) { content() }
}

/** Slides between अ and A. A long press opens the tools. */
@Composable
private fun LanguageSwitch(look: Look) {
    val context = LocalContext.current
    val keyboard by context.keyboardManager()
    val languages by context.subtypeManager()
    val language by languages.activeSubtypeFlow.collectAsState()
    val nepali = language == Subtype.NEPALI
    val place by animateFloatAsState(
        targetValue = if (nepali) 0f else 1f,
        animationSpec = spring(dampingRatio = 0.75f, stiffness = Spring.StiffnessMediumLow),
        label = "language",
    )
    val label = stringRes(if (nepali) R.string.akshar__to_english else R.string.akshar__to_nepali)
    Box(
        modifier =
            Modifier
                .height(34.dp)
                .width(HALF * 2)
                .clip(RoundedCornerShape(17.dp))
                .background(look.text.copy(alpha = 0.08f))
                .combinedClickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = ripple(),
                    onLongClickLabel = stringRes(R.string.akshar__tools),
                    onLongClick = {
                        keyboard.activeState.isActionsOverflowVisible = !keyboard.activeState.isActionsOverflowVisible
                    },
                    onClick = {
                        FlorisImeService.inputFeedbackController()?.keyPress()
                        keyboard.inputEventDispatcher.sendDownUp(TextKeyData.IME_NEXT_SUBTYPE)
                    },
                ).clearAndSetSemantics {
                    contentDescription = label
                    role = Role.Switch
                },
    ) {
        Box(
            Modifier
                .graphicsLayer { translationX = place * HALF.toPx() }
                .padding(3.dp)
                .size(width = HALF - 6.dp, height = 28.dp)
                .background(look.accent, RoundedCornerShape(14.dp)),
        )
        Row(Modifier.fillMaxHeight(), verticalAlignment = Alignment.CenterVertically) {
            for ((letter, chosen) in listOf("अ" to nepali, "A" to !nepali)) {
                Box(Modifier.width(HALF), contentAlignment = Alignment.Center) {
                    BasicText(
                        letter,
                        style =
                            TextStyle(
                                color = if (chosen) look.onAccent else look.faint,
                                fontSize = 16.sp,
                                fontWeight = FontWeight.SemiBold,
                            ),
                    )
                }
            }
        }
    }
}

/** Three suggestions at a time. The rest come with a swipe. */
@Composable
private fun Suggestions(look: Look) {
    val context = LocalContext.current
    val keyboard by context.keyboardManager()
    val words by context.nlpManager()
    val found by words.activeCandidatesFlow.collectAsState()
    val scroll = rememberScrollState()
    LaunchedEffect(found) { scroll.scrollTo(0) }
    BoxWithConstraints(Modifier.fillMaxHeight()) {
        val whole = maxWidth
        val share = maxWidth / found.size.coerceIn(1, SHOWN)
        Row(Modifier.horizontalScroll(scroll).fillMaxHeight(), verticalAlignment = Alignment.CenterVertically) {
            found.forEachIndexed { i, candidate ->
                if (i > 0) Spacer(Modifier.size(1.dp, 18.dp).background(look.text.copy(alpha = 0.12f)))
                Suggestion(
                    candidate = candidate,
                    look = look,
                    modifier = Modifier.widthIn(min = share - 1.dp, max = whole),
                    onClick = {
                        FlorisImeService.inputFeedbackController()?.keyPress()
                        keyboard.commitCandidate(candidate)
                    },
                )
            }
        }
    }
}

@Composable
private fun Suggestion(
    candidate: SuggestionCandidate,
    look: Look,
    modifier: Modifier,
    onClick: () -> Unit,
) {
    val first = candidate.isEligibleForAutoCommit
    Row(
        modifier =
            modifier
                .fillMaxHeight()
                .padding(vertical = 4.dp)
                .clip(RoundedCornerShape(10.dp))
                .clickable(role = Role.Button, onClick = onClick)
                .padding(horizontal = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center,
    ) {
        candidate.icon?.let {
            Icon(it, contentDescription = null, tint = look.accent, modifier = Modifier.size(18.dp))
            Spacer(Modifier.width(4.dp))
        }
        AnimatedContent(
            targetState = candidate.text.toString(),
            transitionSpec = {
                (fadeIn(tween(120)) + slideInVertically(tween(160)) { it / 4 }) togetherWith fadeOut(tween(60))
            },
            contentAlignment = Alignment.Center,
            label = "suggestion",
        ) { text ->
            BasicText(
                text,
                style =
                    TextStyle(
                        color = if (first) look.accent else look.text,
                        fontSize = 18.sp,
                        fontWeight = if (first) FontWeight.SemiBold else FontWeight.Normal,
                    ),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

private val BUTTON = 44.dp
private val HALF = 32.dp
private const val SHOWN = 3
