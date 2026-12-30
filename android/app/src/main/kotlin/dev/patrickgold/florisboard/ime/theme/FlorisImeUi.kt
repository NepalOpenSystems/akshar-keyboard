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

package dev.patrickgold.florisboard.ime.theme


enum class FlorisImeUi(val elementName: String) {
    Root("root"),
    Window("window"),
    WindowInner("window-inner"),
    WindowMoveHandle("window-move-handle"),
    WindowResizeAction("window-resize-action"),
    WindowResizeHandle("window-resize-handle"),
    WindowResizeOverlayFixed("winow-resize-overlay-fixed"),
    FloatingDockToFixedIndicator("floating-dock-to-fixed-indicator"),

    Key("key"),
    KeyHint("key-hint"),
    KeyPopupBox("key-popup-box"),
    KeyPopupElement("key-popup-element"),
    KeyPopupExtendedIndicator("key-popup-extended-indicator"),

    ClipboardHeader("clipboard-header"),
    ClipboardHeaderButton("clipboard-header-button"),
    ClipboardHeaderText("clipboard-header-text"),
    ClipboardSubheader("clipboard-subheader"),
    ClipboardContent("clipboard-content"),
    ClipboardFilterRow("clipboard-filter-row"),
    ClipboardFilterChip("clipboard-filter-chip"),
    ClipboardFilterChipIcon("clipboard-filter-chip-icon"),
    ClipboardFilterChipText("clipboard-filter-chip-text"),
    ClipboardGrid("clipboard-grid"),
    ClipboardItem("clipboard-item"),
    ClipboardItemDescription("clipboard-item-description"),
    ClipboardItemPopup("clipboard-item-popup"),
    ClipboardItemTimestamp("clipboard-item-timestamp"),
    ClipboardItemActions("clipboard-item-actions"),
    ClipboardItemAction("clipboard-item-action"),
    ClipboardItemActionIcon("clipboard-item-action-icon"),
    ClipboardItemActionText("clipboard-item-action-text"),
    ClipboardClearAllDialog("clipboard-clear-all-dialog"),
    ClipboardClearAllDialogMessage("clipboard-clear-all-dialog-message"),
    ClipboardClearAllDialogButtons("clipboard-clear-all-dialog-buttons"),
    ClipboardClearAllDialogButton("clipboard-clear-all-dialog-button"),
    ClipboardHistoryDisabledTitle("clipboard-history-disabled-title"),
    ClipboardHistoryDisabledMessage("clipboard-history-disabled-message"),
    ClipboardHistoryDisabledButton("clipboard-history-disabled-button"),
    ClipboardHistoryLockedTitle("clipboard-history-locked-title"),
    ClipboardHistoryLockedMessage("clipboard-history-locked-message"),

    ExtractedLandscapeInputLayout("extracted-landscape-input-layout"),
    ExtractedLandscapeInputField("extracted-landscape-input-field"),
    ExtractedLandscapeInputAction("extracted-landscape-input-action"),

    GlideTrail("glide-trail"),

    IncognitoModeIndicator("incognito-mode-indicator"),

    InlineAutofillChip("inline-autofill-chip"),

    Media("media"),

    MediaEmojiSubheader("media-emoji-subheader"),
    MediaEmojiKey("media-emoji-key"),
    MediaEmojiKeyPopupBox("media-emoji-key-popup-box"),
    MediaEmojiKeyPopupElement("media-emoji-key-popup-element"),
    MediaEmojiKeyPopupExtendedIndicator("media-emoji-key-popup-extended-indicator"),
    MediaEmojiTab("media-emoji-tab"),

    MediaBottomRow("media-bottom-row"),
    MediaBottomRowButton("media-bottom-row-button"),

    OneHandedPanel("one-handed-panel"),
    OneHandedPanelButton("one-handed-panel-button"),

    Smartbar("smartbar"),
    SmartbarSharedActionsRow("smartbar-shared-actions-row"),
    SmartbarSharedActionsToggle("smartbar-shared-actions-toggle"),
    SmartbarExtendedActionsRow("smartbar-extended-actions-row"),
    SmartbarExtendedActionsToggle("smartbar-extended-actions-toggle"),
    SmartbarActionKey("smartbar-action-key"),

    SmartbarActionTile("smartbar-action-tile"),
    SmartbarActionTileIcon("smartbar-action-tile-icon"),
    SmartbarActionTileText("smartbar-action-tile-text"),
    SmartbarActionsOverflow("smartbar-actions-overflow"),
    SmartbarActionsOverflowCustomizeButton("smartbar-actions-overflow-customize-button"),

    SmartbarActionsEditor("smartbar-actions-editor"),
    SmartbarActionsEditorHeader("smartbar-actions-editor-header"),
    SmartbarActionsEditorHeaderButton("smartbar-actions-editor-header-button"),
    SmartbarActionsEditorSubheader("smartbar-actions-editor-subheader"),
    SmartbarActionsEditorTileGrid("smartbar-actions-editor-tile-grid"),
    SmartbarActionsEditorTile("smartbar-actions-editor-tile"),

    SmartbarCandidatesRow("smartbar-candidates-row"),
    SmartbarCandidateWord("smartbar-candidate-word"),
    SmartbarCandidateWordText("smartbar-candidate-word-text"),
    SmartbarCandidateWordSecondaryText("smartbar-candidate-word-secondary-text"),
    SmartbarCandidateClip("smartbar-candidate-clip"),
    SmartbarCandidateClipIcon("smartbar-candidate-clip-icon"),
    SmartbarCandidateClipText("smartbar-candidate-clip-text"),
    SmartbarCandidateSpacer("smartbar-candidate-spacer"),

    SubtypePanel("subtype-panel"),
    SubtypePanelHeader("subtype-panel-header"),
    SubtypePanelList("subtype-panel-list"),
    SubtypePanelListItem("subtype-panel-list-item"),
    SubtypePanelListItemIconLeading("subtype-panel-list-item-icon-leading"),
    SubtypePanelListItemText("subtype-panel-list-item-text");

    companion object {
        val elementNames by lazy { entries.map { it.elementName } }

        val elementNamesToOrdinals by lazy {
            val enumEntries = entries
            buildMap {
                enumEntries.forEach { entry ->
                    put(entry.elementName, entry.ordinal)
                }
            }
        }
    }

    object Attr {
        const val Code = "code"
        const val Mode = "mode"
        const val ShiftState = "shiftstate"
        const val WindowMode = "windowmode"
    }
}
