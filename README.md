# Daydream for iPhone

Daydream is a personal iPhone app with a pastel, pixel-art menu for **Birthdays, Music, Photos, Icons, Keyboard and Widget Studio**. This repository contains **only the iOS app**. It does not require a server you host; Google Calendar and importing audio from a URL still require an internet connection.

## Features and current limits

- **Birthdays:** add/edit/delete nicknames and dates, show days until the next birthday and the turning age when a birth year is known. February 29 is observed February 28 in non-leap years. Export/import a birthday backup. Google Calendar sign-in and yearly-event sync code is present but requires your own Google OAuth setup and real-account testing; changes that fail offline require a manual retry.
- **Music:** import your own audio from Files, manage playlists, shuffle, repeat one/all, play while the screen is locked, and use Lock Screen controls. An experimental phone-only YouTube audio importer saves a playable M4A stream when available; it may break when YouTube changes and remains subject to YouTube's terms and the content's rights. The importer has not been verified on a physical phone.
- **Photos:** swipe left to mark a photo/video for deletion or right to keep it, then review and confirm the marked items. Swiping itself **does not delete anything**. iOS may ask for its own confirmation. Only photos permitted by your Photos access setting appear; iCloud-only previews may be unavailable offline.
- **Icons:** pick an image from Photos or Files and export a square PNG for an Apple Shortcuts Home Screen launcher. iOS does not let one app replace another app's actual icon. Daydream itself includes a chibi-star app icon.
- **Keyboard:** letters, numbers, symbols and favorite emoji; in-app presets and custom colors, background photo, key size, built-in fonts, and your own `.ttf`/`.otf` font (5 MB max). A separate visual preview shows the style. Applying app settings to the keyboard requires a registered App Group and iOS **Allow Full Access**, a broad permission. This keyboard contains no networking code or key logging. iOS substitutes its own keyboard for passwords and some other fields.
- **Quick Launcher widgets:** small/medium/large Home Screen and circular/rectangular Lock Screen. Choose five shortcut destinations, nine preset themes, Pixel Art or Simple Symbols, labels, patterns including **Castle Garden**, and inner frames. **Widget Studio** in the app lets you choose your own background/tile/text/frame colors and apply them with the widget's **Personal** theme. iOS controls the outer widget shape.
- **Music widgets:** small square and medium rectangle with previous, play/pause and next controls. They use iOS audio-playback intents to operate the app's music player. Import a song first; iOS requires unlocking before a widget button runs on a locked device. Music widget colors follow Widget Studio. Device playback control is not yet verified.

The project builds and **27 iOS simulator unit tests pass**. A signed simulator build rendered the quick-launch widget. Google account changes, Photos deletion, keyboard font sharing, music widget button taps and locked-screen playback have **not** been verified on a physical iPhone. Back up anything important before relying on the app.

## Windows route: cloud build + SideStore

This route does **not** require you to own a Mac. GitHub Actions runs Xcode on a macOS runner and makes an **unsigned IPA**. SideStore signs and installs it with your Apple Account on the iPhone. A VPN profile or SideStore alone cannot turn source code into an IPA.

**VPN availability warning (December 2026):** SideStore's [prerequisites](https://docs.sidestore.io/docs/installation/prerequisites) still link to LocalDevVPN, but that App Store link currently returns **404** and Apple lookup shows no listing in the storefronts checked. A [recent SideStore issue](https://github.com/SideStore/SideStore/issues/1826) reports it was removed. Do **not** download an untrusted replacement IPA, configuration profile or VPN just because the docs are stale.

1. On your **Windows computer**, follow SideStore's [installation guide](https://docs.sidestore.io/docs/installation/install) to set up **iloader** and install SideStore over USB. Pair and trust the phone, enable Developer Mode if asked, and sign in to SideStore using the Apple Account used for iloader. Do not share your Apple password with this repository or anyone helping build it. If the installer insists on LocalDevVPN *before* SideStore is installed, stop and check the current SideStore support instructions rather than guessing.
2. **Possible WireGuard alternative, not verified here:** [WireGuard on the App Store](https://apps.apple.com/app/wireguard/id1441195209) is available in some regions. A [SideStore community issue](https://github.com/SideStore/SideStore/issues/1826) describes this sequence *if your SideStore version offers these settings*: **SideStore → Settings → User Customizations → Export WireGuard Config**; import that config into WireGuard and connect the tunnel; enable **EMProxy (WireGuard) Server** in SideStore; restart SideStore; then **Settings → Developer Options → Start EMProxy**. Use only a config generated by your own SideStore. If these options or WireGuard aren't available in your region, this route is blocked for now—do not assume any VPN will work.
3. On GitHub, open this **private** repository → **Actions → Build iPhone IPA → Run workflow** on `main`. Wait for a green build. This uses macOS runner minutes, which may count against your GitHub plan. The workflow contains **no Apple credentials or signing certificates**.
4. Open that workflow run's **Artifacts** and download **Daydream-unsigned-IPA** to Windows. GitHub downloads an artifact ZIP: extract it to obtain `Daydream-unsigned.ipa`. The artifact expires after seven days; rerun the workflow to make another copy.
5. Move the IPA to **Files** on your iPhone (for example through iCloud Drive). Connect your working SideStore-compatible local VPN and Wi-Fi. In SideStore, use **My Apps → +** to choose the IPA, or share it from Files if your version offers that action. Allow SideStore to sign/install it. If iOS asks you to trust a developer, follow its instructions under **Settings → General → VPN & Device Management**.
6. Look for Daydream's chibi-star icon. Start with a disposable birthday and test the keyboard, widgets, Music widget and Google sign-in **before relying on them**. SideStore re-signs the app **and its extensions**; a free Apple Account may not preserve the App Group entitlements needed for keyboard themes, custom fonts, Widget Studio Personal colors and the Music widget's Now Playing state. This is **unverified on a physical iPhone**, and the unsigned IPA is not itself ready to install without SideStore signing.

**Refresh or update:** SideStore says it attempts background refresh before the free-account signing period expires; keep your supported local VPN connected whenever you install, update or refresh. That does not eliminate Apple's normal **seven-day** profile limit or guarantee you never need to intervene. For a code update, rerun the GitHub workflow, extract the new IPA and install it **over the existing Daydream app** with the **same Apple Account and effective bundle ID**. **Do not delete the app** first; back up birthdays and music. The free SideStore account has app/App ID limits, and the keyboard and widget extensions may use additional IDs. If SideStore changes the effective bundle ID, your Google OAuth client and app data may need attention.

If the workflow fails, read its build log. A build passing on GitHub proves only that the IPA was packaged—not that SideStore can sign every extension or that the finished app works on your phone. The packaging script is `Tools/build_unsigned_ipa.sh`; it verifies that both extensions are inside the IPA. The [first manual GitHub Actions run](https://github.com/alyssadong2006/daydream-ios/actions/runs/50137397382) succeeded: its downloaded artifact contained an unsigned arm64 Daydream app and both keyboard and widget extensions. **SideStore installation on a real iPhone has not been tested.**

## Mac/Xcode route (optional)

1. A Mac with Xcode, an iPhone running iOS 17 or newer, and an Apple Account signed into Xcode. Install [XcodeGen](https://github.com/yonaskolb/XcodeGen) (for example, `brew install xcodegen`).
2. Enough free disk space for Xcode to download packages and build the project. Several GB is recommended.
3. A cable for initial pairing. You can configure wireless device development afterward.

A free Apple Account can install the app for personal testing, but Apple's free development provisioning profile expires after **seven days**. An Apple Developer Program membership avoids the weekly free-account limit but still needs periodic renewal.

### First installation with Xcode

1. Clone this repository or download it to your Mac. Open Terminal in the folder containing `project.yml`.
2. In `project.yml`, choose **unique bundle IDs** for all three targets: `DaydreamHub` (the app), `DaydreamHubKeyboard`, and `DaydreamHubWidget`, such as `com.yourname.daydream`, `com.yourname.daydream.Keyboard` and `com.yourname.daydream.Widget`. **If you have already installed a version containing your data, keep its existing bundle IDs and signing team** or iOS will treat the renamed IDs as different apps.
3. To share keyboard themes/fonts/photos and Widget Studio's Personal colors, register an App Group your Apple team supports. Replace `group.com.alyssa.DaydreamHub` with your group ID in all these files: `DaydreamHub/App.entitlements`, `DaydreamHubKeyboard/Keyboard.entitlements`, `DaydreamHubWidget/Widget.entitlements`, `DaydreamHub/Appearance/AppearanceView.swift`, `DaydreamHub/Appearance/KeyboardFontStore.swift`, `DaydreamHub/Appearance/WidgetStudioView.swift`, `DaydreamHubKeyboard/KeyboardViewController.swift`, `DaydreamHub/WidgetsSupport/MusicWidgetState.swift`, and `DaydreamHubWidget/LauncherWidget.swift`. If your team cannot use App Groups, remove the three entitlements to build the rest of the app; app-to-keyboard themes, Personal widget colors and Now Playing widget state will then be unavailable.
4. Run `xcodegen generate`, then open `DaydreamHub.xcodeproj` in Xcode. The Xcode target retains its internal name **DaydreamHub**, but the Home Screen app is **Daydream**. Don't change the internal `daydreamhub://` URL scheme; widget shortcuts use it.
5. In **Xcode → Settings → Accounts**, sign into your Apple Account. Under the project’s **Signing & Capabilities**, select the **same Team** and **Automatically manage signing** for the app, keyboard and widget targets. Resolve any signing errors.
6. Plug in and unlock your iPhone and tap **Trust** if asked. Select the phone as the run destination. If requested, enable **Settings → Privacy & Security → Developer Mode** on the iPhone, restart and confirm.
7. Select the `DaydreamHub` scheme and click **Run** (`⌘R`). If iOS asks you to trust the developer, follow its instructions under **Settings → General → VPN & Device Management**. Look for the chibi-star icon labelled **Daydream**.

**Do not delete the existing app** just to install a newer build. Deleting it can remove your birthdays, audio, playlists and settings.

### Reload using Xcode

1. Leave Daydream **installed** on the phone, even if iOS says it is unavailable.
2. On the Mac, open the same project, choose the same Apple Team and **the same three bundle IDs**, then select your phone and click **Run** (`⌘R`) again. Xcode re-signs and installs over the app. This should preserve its local data; a different team, bundle ID or sideloading tool that uninstalls first may not.
3. If the updated widget looks stale, reopen the widget gallery or remove and re-add **the widget**, not the app. For reliable simulator widget previews, use a **signed** Xcode Run build. Unsigned simulator test builds have shown WidgetKit/App Intent helper errors and blank placeholder widgets.

## Back up your data first

- In **Birthdays**, tap **Backup → Export Backup** and save the JSON somewhere outside Daydream, such as iCloud Drive or your Mac. **Import Backup** merges records without deleting existing ones. The file contains nicknames, dates and Google event IDs; keep it private.
- Imported audio is under **Files → On My iPhone → Daydream → Music**. Copy it elsewhere before deleting the app or switching bundle IDs. Restore through **Music → Import Files**. Reimporting audio does **not** recreate playlists; an all-in-one music backup has not been built.
- Keyboard backgrounds and imported fonts have local app-container copies to help recover from a replaced simulator App Group container, but those copies also disappear if you delete the whole app.

## Add and customize widgets

**Quick Launcher on the Home Screen:** long-press an empty area → **Edit → Add Widget → Daydream → Quick Launcher**. Choose small, medium or large. Small opens one feature; medium shows three shortcuts and large shows five. For the Lock Screen, long-press it → **Customize** → choose Daydream's circular or rectangular Quick Launcher.

Long-press a placed widget → **Edit Widget** to choose its shortcuts, Theme, Background Pattern (Stars & Clouds, Castle Garden, Pixel Checks, Confetti or Plain), Frame Style, rounded/square inner tiles, pixel/symbol icons and labels. iOS determines the widget's outer rounded silhouette; Frame Style changes the design **inside** it. For your own palette, choose colors under **Daydream → Widget Studio** in the app, then choose **Theme → Personal** on the placed widget.

**Music widget:** use Add Widget again and select **Daydream → Music**. Choose a **small square** or **medium rectangle**. Import at least one song in the app first. The three buttons are previous, play/pause and next; music widget colors use Widget Studio. WidgetKit may delay the displayed song or play-state refresh. Audio can continue while the screen is locked, but iOS requires authentication before a locked-screen widget button acts.

## Connect Google Calendar (optional)

1. Create your own Google Cloud project, enable the **Google Calendar API**, configure its OAuth consent screen and add your Google account as a test user if the app is in Testing mode. Request the `https://www.googleapis.com/auth/calendar.events` scope.
2. Create an **iOS OAuth client** for the app bundle ID you chose. In `project.yml`, replace `REPLACE_WITH_GOOGLE_IOS_CLIENT_ID` and the placeholder reversed-client-ID callback scheme with the actual client ID and scheme. **Never add a client secret or your Google password to this project.**
3. Run `xcodegen generate` and install the updated build over the existing app. Open **Daydream → Birthdays → Google Calendar** and sign in. Newly saved birthdays attempt to sync; long-press older birthdays to choose **Sync to Google Calendar**. If a sync fails offline, retry it after reconnecting.

Until setup is complete the Calendar screen shows a setup explanation, not a working sign-in button. **Test create and future-only deletion with throwaway events** before trusting them, especially if a recurring occurrence was edited directly in Google Calendar. Editing a linked birthday's month/day is not automatically migrated to its old calendar series.

## Keyboard setup

On the iPhone open **Settings → General → Keyboard → Keyboards → Add New Keyboard** and select **Daydream Keyboard**. In a normal text field, hold the globe key and choose it. Adding a keyboard does not switch to it automatically. Use `123` for numbers, `#+=` for symbols and the emoji favorites key for a small emoji page; use the globe to switch to Apple's full emoji keyboard.

Customize it in **Daydream → Keyboard**, where you can pick themes, colors, a background image from Photos/Files, a built-in font or **Import font (.ttf / .otf)** from Files. Fonts must be at most 5 MB and licensed for your use. The app previews the style; tap **View full-size keyboard** for its letter layout. To apply shared app settings, turn on **Allow Full Access** for Daydream Keyboard in iOS Settings, then switch to another keyboard and back. This is a broad iOS permission even though the keyboard code does not access the network or log typing. The keyboard shows a message above its keys when Full Access or App Group sharing is unavailable. Password fields and some apps still use the system keyboard.

## Build and test in the simulator

```sh
xcodegen generate
xcodebuild -project DaydreamHub.xcodeproj -scheme DaydreamHub \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  CODE_SIGNING_ALLOWED=NO test
```

Tests can use `CODE_SIGNING_ALLOWED=NO`; **widget previews should be inspected in a signed simulator or device build**, not an unsigned test installation. Third-party notices are in `THIRD_PARTY_NOTICES.md` and the bundled font's `DaydreamHub/Fonts/OFL.txt`.
