# Cinejoy TV voor iOS / iPadOS

Native iOS-poort van `Cinejoy-TV-Enhanced` (v1.11): een full-screen `WKWebView` rond `cinejoy.pk`, met dezelfde site-chrome-verwijdering en spelerlogica als de Android-app.

## Wat is overgenomen van Android v1.11
- **Chat / footer-e-mail / Sign in** verborgen via selector-CSS (`HIDE_SITE_CHROME_JS`), bij elke navigatie opnieuw toegepast zodat SPA-rerenders gedekt zijn.
- **Spelerbediening** auto-hide na 3,5 s (instelbaar), auto-confirm "Good news!"-dialoog, auto-skip "Skip recap"/"Skip intro", herstel bij streamproblemen (`Servers`-knop / reload), `pointerdown→pointerup→click`-activatie en toetsenbord-/HID-afstandsbediening (←/→ ±10 s, Enter/Space play-pause).
- **Now Playing / Control Center** via `MPNowPlayingInfoCenter` + `MPRemoteCommandCenter` (play/pause/seek/next/prev).
- **Instellingen** (tandwiel rechtsboven): start-URL, User-Agent, hide-delay — opgeslagen in `UserDefaults`.
- **Popups** (`target=_blank`) worden in dezelfde WebView geladen (equivalent van Android `onCreateWindow`).
- **AirPlay-knop** (`AVRoutePickerView`) rechtsboven voor AirPlay-ontvangers.

## Verschil met Android
- **Geen Google Chromecast / TADAAM Box**: iOS gebruikt AirPlay, niet de Cast SDK. Een Chromecast-achtige TADAAM Box is dus geen AirPlay-ontvanger. Daarnaast geldt voor AirPlay dezelfde stream-beperking als voor de Default Media Receiver: de ontvanger moet de `lightspeed.st`-HLS zelf kunnen ophalen met de juiste Referer/cookies/tokens.
- **Geen Android `max_volume` / TV-DPAD-navigatie**: op iOS regelen de fysieke volumeknoppen altijd het systeemvolume; de Siri Remote / toetsenbord werkt via de standaard WebView- en Now Playing-commando's.

## IPA bouwen zónder Mac (GitHub Actions)
1. Maak een gratis GitHub-account en upload de **inhoud** van deze map (`project.yml`, `Sources/`, `Resources/`, `.github/`) naar de root van een nieuwe repository (bijv. `Cinejoy-TV-iOS`).
2. Open de repo op github.com → **Actions** → **Build CinejoyTV iOS IPA (unsigned)** → **Run workflow**.
3. Download na ~2–5 min het artifact **`CinejoyTV-unsigned-ipa`** en pak het uit: `CinejoyTV-unsigned.ipa`.

## IPA ondertekenen en op de iPad installeren (Windows)
Je hebt geen betaald Apple Developer-account nodig; een gewone Apple ID volstaat (7 dagen geldig, daarna opnieuw sideloaden).

1. Installeer **iTunes** (al gedaan op deze PC) en **Sideloadly** (https://sideloadly.io).
2. Sluit de iPad aan via USB en **vertrouw deze computer** op de iPad (als de vraag verschijnt; anders: Instellingen → Algemeen → Overdracht/Reset → Vertrouw).
3. Start Sideloadly → kies de iPad → sleep `CinejoyTV-unsigned.ipa` in het IPA-vak → vul je Apple ID + app-specifiek wachtwoord in → **Start**.
4. Op de iPad: Instellingen → Algemeen → **VPN & Appbeheer** → tik op het profiel van `com.cinejoy.tv.ios` → **Vertrouwen**.
5. Open de app "Cinejoy TV".

## Lokaal bouwen (alleen met Mac + Xcode)
```bash
brew install xcodegen
cd Cinejoy-TV-iOS
xcodegen generate
xcodebuild -project CinejoyTV.xcodeproj -scheme CinejoyTV -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' build
```

## Alternatief zonder sideloaden (direct op de iPad)
Open `https://cinejoy.pk/` in Safari en kies **Deel → Zet toe aan startscherm**. Dat geeft een full-screen web-app, maar zónder de chrome-verwijdering, auto-hide/auto-skip, Now Playing-integratie en AirPlay-knop uit deze app.

## Bestanden
- `Sources/AppDelegate.swift` — app-entrypoint
- `Sources/ViewController.swift` — WKWebView, JS-bridge, Now Playing, AirPlay, overlay
- `Sources/SettingsView.swift` — instellingenformulier
- `Sources/CinejoyJS.swift` — 1-op-1 poort van `HIDE_SITE_CHROME_JS` + `TV_REMOTE_JS` uit Android v1.11, met `window.webkit.messageHandlers.cinejoyMedia`
- `project.yml` — xcodegen-specificatie (bundle id `com.cinejoy.tv.ios`, iOS 15+, iPhone + iPad)
- `Resources/Info.plist`, `Resources/Assets.xcassets` — metadata en icoon
- `.github/workflows/build-ios.yml` — cloud IPA-build
