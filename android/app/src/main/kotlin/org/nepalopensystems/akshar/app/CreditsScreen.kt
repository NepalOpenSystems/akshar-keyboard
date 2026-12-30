package org.nepalopensystems.akshar.app

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.mikepenz.aboutlibraries.ui.compose.android.produceLibraries
import com.mikepenz.aboutlibraries.ui.compose.m3.LibrariesContainer
import dev.patrickgold.florisboard.R

/** The people whose work Akshar stands on, and their licences. */
@Composable
fun CreditsScreen(back: () -> Unit) {
    val libraries by produceLibraries()
    Column(Modifier.fillMaxSize().safeDrawingPadding()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconButton(back) {
                Icon(Icons.AutoMirrored.Rounded.ArrowBack, stringResource(R.string.akshar__back))
            }
            Text(stringResource(R.string.akshar__credits), style = MaterialTheme.typography.titleLarge)
        }
        LibrariesContainer(
            libraries,
            Modifier.fillMaxSize(),
            header = {
                item {
                    Text(
                        stringResource(R.string.akshar__credits_text),
                        Modifier.padding(horizontal = 20.dp, vertical = 12.dp),
                        style = MaterialTheme.typography.bodyMedium,
                    )
                }
            },
        )
    }
}
