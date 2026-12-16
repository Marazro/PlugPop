<p align="center">
  <img src="docs/images/icon.png" width="128" alt="PlugPop icon">
</p>

<h1 align="center">PlugPop</h1>

<p align="center">
  <b>A soap bubble for everything you plug into your Mac.</b><br>
  Plug in a drive, a keyboard, your iPhone or a charger – a little glass bubble rises from the corner of your screen, tells you what it is, and pops.
</p>

<p align="center">
  <a href="../../releases/latest"><b>⬇︎ Download the latest version</b></a> ·
  macOS 14 Sonoma or later · Apple silicon
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/bubbles-dark.jpg">
    <img src="docs/images/bubbles.jpg" width="640" alt="PlugPop bubbles rising from the corner of the screen">
  </picture>
</p>

<p align="center">
  <a href="docs/video/plugpop-promo-en.mp4"><img src="docs/images/promo.gif" width="360" alt="PlugPop in action: plug in a drive, an iPhone or AirPods and a bubble rises and pops"></a><br>
  <sub>▶︎ <a href="docs/video/plugpop-promo-en.mp4">Watch the video</a> · <a href="docs/video/plugpop-promo-de.mp4">Video auf Deutsch</a></sub>
</p>

## Features

- **Instant bubbles** – appear the moment something is connected, rise with a gentle wobble and pop with a sound, droplets and trackpad haptics.
- **Real names** – `Samsung T7 Shield · 1 TB`, `Razer DeathAdder V3`, `iPhone von Alex`, `MagSafe · 70 W`. A built-in brand table turns cryptic USB IDs into readable names.
- **Knows a lot of hardware** – USB and Thunderbolt devices, docks and hubs, drives and USB sticks, displays, chargers, headphones, Ethernet, audio interfaces, cameras, Bluetooth devices, iPhone and iPad.
- **Several devices at once** – plug in a dock and get up to three bubbles side by side plus a summary bubble.
- **Unplugged too** – a smaller bubble tells you when something was disconnected or ejected.
- **Click a drive bubble** to open it in Finder, right-click to eject.
- **Made for macOS** – Liquid Glass look, menu bar app, settings window like Apple's own apps, German and English.
- **Polite** – stays quiet in full screen (presentations, movies, games), respects *Reduce Motion*, announces devices to VoiceOver, hidden from screenshots and screen sharing.
- **Light on battery** – no polling. PlugPop sleeps until macOS reports a new device.

<p align="center">
  <img src="docs/images/settings-bubbles.png" width="480" alt="PlugPop settings">
</p>

## Install

1. Download **PlugPop.dmg** from the [latest release](../../releases/latest).
2. Open it and drag **PlugPop** onto the **Applications** folder.
3. Start PlugPop from Applications. The bubble icon appears in the menu bar.

> **"Apple could not verify PlugPop…"**
> PlugPop is a free hobby project and not (yet) notarized by Apple. To open it anyway:
> open **System Settings › Privacy & Security**, scroll down and click **Open Anyway** next to PlugPop.
> You only need to do this once.

## Settings

Click the bubble icon in the menu bar, then **Settings…**

| | |
|---|---|
| **Position** | bottom left or bottom right |
| **Style** | text inside the bubble, or a label below it |
| **Size** | small, medium, large, extra large |
| **Display time** | 1–10 seconds – the longer, the higher the bubble floats |
| **Sound / haptics** | pop sound and trackpad feedback |
| **Detection** | Bluetooth devices, bubbles when unplugging, hide in full screen |
| **Launch at login** | start PlugPop automatically |

## Privacy

PlugPop runs entirely on your Mac. It collects nothing and sends nothing anywhere.
It asks for Bluetooth access only to show a bubble when a Bluetooth device connects.

## Build from source

You only need the Xcode Command Line Tools, no Xcode project:

```sh
xcode-select --install          # once
git clone https://github.com/Marazro/PlugPop.git
cd PlugPop
./build.sh                      # → build/PlugPop.app and build/PlugPop.dmg
open build/PlugPop.app
```

`PLUGPOP_TEST=1 ./build.sh` builds a test version with a Dock icon, a preview of every bubble type and a menu to trigger them.

## License

See [LICENSE](LICENSE).

---

<details>
<summary><b>🇩🇪 Deutsch</b></summary>

**PlugPop** zeigt bei allem, was du an deinen Mac ansteckst, eine kleine Seifenblase: Sie steigt aus der Bildschirmecke auf, zeigt den echten Namen des Geräts (z. B. „iPhone von Alex“, „Samsung T7 Shield · 1 TB“, „MagSafe · 70 W“) und platzt mit Geräusch.

**Installieren:** PlugPop.dmg aus dem [neuesten Release](../../releases/latest) laden, öffnen, PlugPop auf „Applications“ ziehen und aus dem Programme-Ordner starten.

**„Apple konnte nicht überprüfen …“:** PlugPop ist ein kostenloses Hobbyprojekt und (noch) nicht von Apple notarisiert. Einmalig unter **Systemeinstellungen › Datenschutz & Sicherheit** ganz unten auf **Trotzdem öffnen** klicken.

**Datenschutz:** PlugPop läuft komplett auf deinem Mac, sammelt nichts und sendet nichts.

Die App folgt automatisch der Systemsprache (Deutsch oder Englisch).
</details>
