/*
 * Copyright (C) 2021-2025 The FlorisBoard Contributors
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 * http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

package dev.patrickgold.florisboard.ime.core

import android.content.Context
import dev.patrickgold.florisboard.app.FlorisPreferenceStore
import dev.patrickgold.florisboard.ime.keyboard.CurrencySet
import dev.patrickgold.florisboard.keyboardManager
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import org.florisboard.lib.kotlin.collectLatestIn

/** Switches between the two languages of the keyboard. */
class SubtypeManager(context: Context) {
    private val prefs by FlorisPreferenceStore
    private val keyboardManager by context.keyboardManager()
    private val scope = CoroutineScope(Dispatchers.Default)

    val subtypes = listOf(Subtype.NEPALI, Subtype.DEFAULT)

    private val active = MutableStateFlow(Subtype.NEPALI)
    val activeSubtypeFlow: StateFlow<Subtype> = active.asStateFlow()
    val activeSubtype get() = active.value

    init {
        prefs.localization.activeSubtypeId.asFlow().collectLatestIn(scope) { id ->
            active.value = getSubtypeById(id) ?: Subtype.NEPALI
        }
    }

    fun getCurrencySet(subtypeToSearch: Subtype): CurrencySet =
        keyboardManager.resources.currencySets.value[subtypeToSearch.currencySet] ?: CurrencySet.Fallback

    fun getSubtypeById(id: Long): Subtype? = subtypes.find { it.id == id }

    fun switchToSubtypeById(id: Long) {
        // The keys change at once. The choice is saved in its own time.
        active.value = getSubtypeById(id) ?: return
        scope.launch { prefs.localization.activeSubtypeId.set(id) }
    }

    fun switchToNextSubtype() {
        switchToSubtypeById(subtypes[(subtypes.indexOf(activeSubtype) + 1) % subtypes.size].id)
    }

    /** With two languages, the one before is also the next. */
    fun switchToPrevSubtype() = switchToNextSubtype()
}
