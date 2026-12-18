# Daydream keyboard: iOS capability audit

The keyboard is a **custom keyboard extension**, not a skin for Apple's keyboard. This is a platform boundary, not a missing permission. All Daydream suggestions and emoji lookup run locally. Its appearance and input behavior still need verification on a physical iPhone with the actual iLoader signature.

| Native iOS feature | Daydream status | Constraint / next step |
| --- | --- | --- |
| Letter, number, symbol keys, caps lock, Return, Delete | Implemented; key sizes are modestly increased | Verify touch targets, repeat Delete, landscape and smaller phones on-device. |
| Word suggestions and conservative autocorrection | Local `UITextChecker` + horizontally scrollable Daydream suggestion row | **Not Apple QuickType** or Apple's personalized/inline prediction. The host app may reserve its own accessory area above the keyboard. |
| Emoji from typed English words | Offline Unicode-name/keyword matches in Daydream's suggestion row | Limited vocabulary and context, not Apple's predictive model; verify candidate selection on-device. |
| Emoji keyboard and press/slide variants | OS-filtered bundled Unicode list; one default tile per identifiable family | Long-press picker groups known skin-tone, gender and couple/family forms. Unsupported device emoji are filtered conservatively; Apple's Genmoji, stickers, and Memoji are unavailable here. |
| Simplified Chinese Pinyin | Small offline dictionary; raw Latin text is marked in the field until a candidate is selected | Not Apple's full Chinese input engine. Switching to EN without choosing preserves Latin letters; verify in multiple host apps. |
| Native keyboard appearance and bottom globe/microphone strip | **Not controllable by a keyboard extension** | The top host/system accessory and the bottom system controls cannot be removed or recolored reliably by Daydream. Switch to Apple's keyboard for seamless native UI. |
| Dictation | **Unavailable to extensions** | Use the globe key to switch to Apple's keyboard and its microphone. |
| Password fields and phone-pad fields | iOS replaces third-party keyboards | Expected security/keyboard-trait behavior; don't attempt to bypass. |
| Password AutoFill, QuickType model, inline correction UI, system text replacement, Genmoji | No public API to embed Apple's implementations | Do not represent local approximations as Apple integration. |
| Swipe/gesture typing, trackpad-style cursor control, double-space period, automatic capitalisation, one-handed layout, accent long-press | Not currently implemented | Technically possible to implement some independently, but requires design, accessibility and device testing; not part of this build. Cursor movement and selection remain constrained by the host's text-input API. |
| Key press previews, touch feedback, globe switching | Implemented in part | Press previews must stay inside the extension bounds; check VoiceOver and haptics on-device. |
| Daydream photo/theme sharing between app and extension | Depends on a matching, working signed App Group entitlement | “Theme sharing unavailable” in an unsigned simulator build is not evidence about an iPhone build; if it appears on the phone, check extension signing. It isn't fixed by Full Access alone. |

Sources: [Apple's Custom Keyboard extension guide](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/CustomKeyboard.html) (feature ownership, dedicated API limitations, microphone, secure/phone fields, visual bounds), [UITextDocumentProxy](https://developer.apple.com/documentation/uikit/uitextdocumentproxy) (the text interface available to custom keyboards), [UITextChecker](https://developer.apple.com/documentation/uikit/uitextchecker) (the spelling API used for local suggestions). These limitations apply even when Daydream has Full Access.
