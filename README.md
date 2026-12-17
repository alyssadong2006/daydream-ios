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

This route does **not** require you to own a Mac. GitHub Actions runs Xcode on a macOS runner and makes an **unsigned IPA**. SideStore signs and installs it with your Apple Account on the iPhone. A VPN profile or SideStore alone cannot turn source code into an IPA. SideStore's [README](https://github.com/SideStore/SideStore#readme) lists Xcode and Rustup for people **building SideStore itself from source**; you do not need those tools on Windows to install its prebuilt app with iloader.

**VPN availability warning (December 2026):** SideStore's [prerequisites](https://docs.sidestore.io/docs/installation/prerequisites) and [README](https://github.com/SideStore/SideStore#readme) still mention LocalDevVPN, but its App Store link currently returns **404** and Apple lookup shows no listing in the storefronts checked. A [recent SideStore issue](https://github.com/SideStore/SideStore/issues/1826) reports it was removed. SideStore's [older WireGuard guide](https://docs.sidestore.io/docs/advanced/alternative#wireguard) explicitly warns of version restrictions; the newer SideStore-generated EMProxy configuration below comes from a community report, not an updated official installation guide. **Do not** download an untrusted replacement IPA, VPN or configuration profile.

1. **Check prerequisites:** Daydream requires iOS **17+**; SideStore's [prerequisites](https://docs.sidestore.io/docs/installation/prerequisites) require a passcode, Wi-Fi (cellular alone is not enough), an Apple Account and a computer for first setup. On Windows, use **64-bit Windows**; SideStore specifically excludes 32-bit Windows and Windows 10 on ARM. Install iTunes (SideStore recommends the [download from Apple](https://www.apple.com/itunes/download/win64)); if it cannot find your phone, its guide suggests trying the [Apple Devices app](https://apps.microsoft.com/detail/9np83lwlpz9k?hl=en-US&gl=US).
2. **Install SideStore with the official Windows iloader:** get the [Windows x64 MSI](https://github.com/nab138/iloader/releases/latest/download/iloader-windows-x64.msi) from the [iloader project](https://github.com/nab138/iloader#readme) or `iloader.app`, not a mirror. Connect and unlock the phone over USB, tap **Trust**, open iloader, sign in to your Apple Account, select your phone, and choose **Install SideStore (Stable)**. SideStore's [installation page](https://docs.sidestore.io/docs/installation/install) then walks through trusting the Developer App under **Settings → General → VPN & Device Management** and enabling Developer Mode if prompted. Sign in to SideStore with the **same** Apple Account. Do not share that password with this repository or anyone helping build it. If iloader insists on LocalDevVPN *before* SideStore is installed, stop and check SideStore's current support instructions.
3. **Set up a supported local VPN:** [WireGuard on the App Store](https://apps.apple.com/app/wireguard/id1441195209) is available in some regions. A [SideStore community report](https://github.com/SideStore/SideStore/issues/1826) describes this *version-dependent* sequence: in SideStore, **Settings → User Customizations → Export WireGuard Config**; import **that file generated by your own SideStore** into WireGuard and connect its tunnel; enable **EMProxy (WireGuard) Server** in SideStore; restart SideStore; then **Settings → Developer Options → Start EMProxy**. This route is **not verified here**. If those options or WireGuard are missing, stop—an arbitrary VPN won't substitute for SideStore's local tunnel.
4. **Refresh SideStore itself before installing Daydream:** when the VPN is working, open **SideStore → My Apps** and tap SideStore's **7 DAYS** counter. SideStore's [FAQ](https://docs.sidestore.io/docs/faq) says this initial refresh corrects the app group ID assigned by iloader; installing other apps first can make them disappear. If refresh fails, do not install Daydream yet. The [installation guide](https://docs.sidestore.io/docs/installation/install) may ask you to allow a new signing certificate. A pairing file can expire after an iOS update/reset or unexpectedly; SideStore says to replace it with iloader when that happens.
5. **Build Daydream:** in this **private** GitHub repository, open **Actions → Build iPhone IPA → Run workflow** on `main`. Wait for a green build. It uses macOS runner minutes, which may count against your GitHub plan, but stores **no Apple credentials or signing certificates**.
6. **Download the IPA:** under that run's **Artifacts**, download **Daydream-unsigned-IPA** to Windows. GitHub downloads an artifact ZIP; extract it to get `Daydream-unsigned.ipa`. The artifact expires after seven days, but the workflow can be rerun.
7. **Install through SideStore:** move the IPA to **Files** on the iPhone (for example using iCloud Drive). With Wi-Fi and your **working local VPN** connected, use **SideStore → My Apps → +** to select it (or Share from Files if your SideStore version offers that action). Let SideStore sign/install it. If iOS asks, trust the developer under **Settings → General → VPN & Device Management**.
8. **Test first:** look for Daydream's chibi-star icon. Use a disposable birthday and try Music, keyboard and widgets before relying on them. SideStore re-signs the app **and its extensions**; a free Apple Account may not preserve the App Group entitlements needed for keyboard themes, custom fonts, Widget Studio Personal colors and the Music widget's Now Playing state. **No SideStore installation on a physical iPhone has been verified.**

**Refresh or update:** SideStore says it attempts background refresh, but Apple's free **seven-day** profile limit remains. Keep a working SideStore-compatible local VPN and Wi-Fi available for installs/refreshes, and check **My Apps** periodically. For new Daydream code, rerun the GitHub workflow and install the new IPA **over** Daydream with the **same Apple Account and effective bundle ID**. **Do not delete Daydream**; back up birthdays and music first. SideStore's FAQ says a free account supports **three active apps including SideStore and up to ten App IDs per week**; Daydream's extensions may use additional IDs. If SideStore changes the effective bundle ID, data and Google OAuth may need attention.

**If the VPN route is unavailable:** iloader's [README](https://github.com/nab138/iloader#readme) says it can also **import any IPA directly** from Windows over USB. That is a possible manual fallback for the same GitHub-built IPA, **not** automatic SideStore refresh: you would need to re-sign/reinstall before the seven-day expiry, and Daydream's keyboard/widget entitlements still require real-device testing. Do not assume this option preserves your existing installation or data without a backup.

If the workflow fails, read its build log. A build passing on GitHub proves only that the IPA was packaged—not that SideStore can sign every extension or that the finished app works on your phone. The packaging script is `Tools/build_unsigned_ipa.sh`; it verifies that both extensions are inside the IPA. The [first manual GitHub Actions run](https://github.com/alyssadong2006/daydream-ios/actions/runs/50137397382) succeeded: its downloaded artifact contained an unsigned arm64 Daydream app and both keyboard and widget extensions. **SideStore installation on a real iPhone has not been tested.**

### Windows/SideStore troubleshooting

- **No LocalDevVPN in the App Store:** this is a documented gap, not a search mistake. Try the conditional WireGuard/EMProxy steps above only if SideStore offers those controls; otherwise use iloader's manual USB IPA import or wait for updated official SideStore instructions. Do not add a random VPN profile.
- **iloader cannot see the phone:** unlock it, accept **Trust**, check the cable, and use the iTunes or Apple Devices drivers recommended in SideStore's [prerequisites](https://docs.sidestore.io/docs/installation/prerequisites). The official [iloader troubleshooting page](https://github.com/nab138/iloader#troubleshooting) covers its Windows logs; never include Apple Account credentials in a shared log.
- **SideStore refresh says no Wi-Fi/VPN or the pairing file is invalid:** confirm Wi-Fi and your supported local tunnel, restart SideStore, then follow SideStore's [common issues](https://docs.sidestore.io/docs/troubleshooting/common-issues). Its installation guide warns that pairing files can expire after iOS updates or unexpectedly; use iloader to replace the file if needed.
- **The widget or keyboard installs but loses shared themes/Now Playing:** SideStore's re-signing may not retain App Group permissions with a free account. This is a device-signing limitation to diagnose, not a reason to give an installer extra Apple credentials or install an unknown profile.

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
