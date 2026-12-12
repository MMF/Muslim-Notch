# Muslim Notch

A small, native macOS menu-bar app that lives in the MacBook notch. Every hour (or at the
interval you choose) a quiet reminder grows out of the notch to remember Allah, and it shows
prayer times with Arabic alerts before each adhan. It never steals focus, never makes a sound
unless you ask it to, and never opens anything on its own.

<p align="center">
  <img src="docs/screenshots/reminder.gif" width="720" alt="Animated demo: the reminder grows out of the notch, the pointer hovers on it for two seconds while a ring fills, the panel opens on Azkar, then the Quran and prayer tabs are selected, and the panel collapses back into the notch">
</p>

## Download

**[Download Muslim Notch for Mac (.dmg)](https://github.com/MMF/Muslim-Notch/releases/latest/download/Muslim-Notch.dmg)**
— macOS 14 Sonoma or later, Apple Silicon and Intel. Free, about 3 MB.

1. Open the downloaded file and drag **Muslim Notch** onto **Applications**.
2. Open it from Applications. The app is not notarized by Apple yet, so the first time macOS
   says it can't verify it: open **System Settings → Privacy & Security**, scroll down and click
   **Open Anyway**. You only need to do this once.
3. Look for the ☾ icon in the menu bar, then set your location in **Settings → Prayer**.

All versions are listed on the [Releases](https://github.com/MMF/Muslim-Notch/releases) page.

## Features

### A reminder that grows out of the notch
At each interval the notch widens slightly to show a tasbeeh and a Mushaf. The icons spring
out from behind the notch, the beads ripple once, and the Mushaf opens, then everything stays
still. The reminder hides itself after a minute (configurable).

It **only opens if you mean it**: hover over it for 2 seconds (configurable, 1–5 s). A thin
ring and bar fill up while you hover, and moving away early cancels it.

### Azkar, with a tasbeeh counter
<img src="docs/screenshots/azkar.png" width="720" alt="Azkar tab">

- One dhikr at a time in a large Arabic typeface. Switch with a swipe or scroll, the arrows, or the dots.
- Click **anywhere on the panel** to count, with a soft press animation, a haptic tap and a
  small celebration when you reach the target (33, 99, 100 or your own). Counts reset daily.
- Add, edit, reorder and delete azkar in Settings. Choose whether each reminder moves on to the next dhikr or always opens on the same one.

### Quran, one ayah at a time
<img src="docs/screenshots/quran-ayah.png" width="720" alt="Quran tab showing Ayat al-Kursi">

- Full Uthmani text, fully offline, in the Amiri Quran font, with ornamental ayah markers (۝) in Arabic-Indic numerals.
- The basmala is shown as a header. The text always stays at the font size you chose; for long ayahs
  the panel grows taller to fit, up to 80% of the screen height, beyond which the ayah scrolls.
- Surah picker and jump-to-ayah. It remembers where you stopped, so each reminder continues from there.

<img src="docs/screenshots/quran.png" width="720" alt="Quran tab: start of Surah Ya-Sin with the basmala header">

### Prayer times
<img src="docs/screenshots/prayer-times.png" width="720" alt="Prayer times tab">

- Plain black and white, in Arabic: the next prayer with a **live countdown to its adhan**, then the five prayers,
  each with its own icon. The next prayer is outlined, past ones are dimmed, and Jumu'ah is shown on Fridays.
- Calculated offline with standard astronomical formulas: 14 calculation methods, Shafi'i / Hanafi Asr,
  high-latitude rules and per-prayer minute adjustments. In testing it matched
  [Aladhan](https://aladhan.com) to within a minute in Cairo, Makkah, London, Oslo and New York.
- Location: detect it once (Location Services) or pick one of 31 major cities.
- Open it any time from the menu bar with **Show Prayer Times** (⌘P), or with the **صلاة** tab.

### Prayer alerts in the notch
Fifteen minutes before each adhan (configurable), the notch shows the prayer with a live countdown:

<img src="docs/screenshots/prayer-soon.png" width="720" alt="Pre-adhan alert: صلاة الفجر بعد ١٤:٣٢">

At the adhan it shows the prayer that has come in:

<img src="docs/screenshots/prayer-adhan.png" width="720" alt="Adhan alert: صلاة الفجر حان الآن">

Hovering over either alert opens the prayer times.

### Works on any Mac
On Macs and external displays without a notch, it shows a small pill at the top centre of the screen.
You can choose which display to use.

<img src="docs/screenshots/no-notch.png" width="720" alt="Pill on a display without a notch">

### Stays out of your way
- A menu-bar app only: no Dock icon, never in ⌘-Tab, and it never takes keyboard focus.
- Stays quiet while a full-screen app or presentation is in front, and (best effort) during Focus / Do Not Disturb.
- Active hours and days, pause for an hour or until tomorrow, and an optional soft sound (off by default).
- Close to zero CPU when idle: no polling, just one timer set for the next reminder, rescheduled after sleep and wake.
- Supports Reduce Motion (simple fades instead of springs) and VoiceOver labels.

## Build from source

Requirements: macOS 14 Sonoma or later. Building needs Swift 5.9+; the Xcode Command Line Tools are enough.

```sh
git clone https://github.com/MMF/Muslim-Notch.git
cd Muslim-Notch
./build.sh --install    # builds, copies to /Applications, and launches
```

Other options:

```sh
./build.sh              # release build -> build/Muslim Notch.app
./build.sh --run        # build and launch from build/
./build.sh --debug      # debug build
./build.sh --dmg        # also package build/Muslim-Notch.dmg (what the Releases page offers)
```

Look for the ☾ icon in the menu bar. Then:
1. Open **Settings → Prayer** and choose **Detect My Location** or a city.
2. Use **Show Reminder Now** (⌘R) to see a reminder straight away, and **Show Prayer Times** (⌘P).
3. Turn on **Launch at login** in **Settings → General**. This works best when the app is installed in /Applications.

> With only the Command Line Tools installed, `build.sh` compiles against the macOS 26 SDK they
> include, because the macOS 27 SDK's SwiftUI macros ship with Xcode. With Xcode you can also
> `open Package.swift`.

## How it works

| Area | Files |
| --- | --- |
| App, menu bar, settings scene | `App/` |
| Notch panel (non-activating `NSPanel`), geometry, hover intent, views | `Notch/` |
| Reminder scheduling, full-screen / Focus checks | `Reminder/` |
| Azkar store and tab | `Azkar/` |
| Quran store and tab | `Quran/` |
| Prayer calculation, alerts scheduler, tab and notch alert | `Prayer/` |
| Settings model and window | `Settings/` |

Testing aids:
- `open "build/Muslim Notch.app" --args --show-now` shows a reminder at launch, and `--show-prayer-alert` shows a prayer alert.
- In debug builds, `--render-demo <dir>` writes the frames of the animated demo at the top of this page. Encode them with:
  `ffmpeg -framerate 20 -i <dir>/f%04d.png -vf "split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=5:diff_mode=rectangle" -loop 0 docs/screenshots/reminder.gif`
- In debug builds, `"build/Muslim Notch.app/Contents/MacOS/MuslimNotch" --render-snapshots <dir>` renders
  every notch state to PNG. The screenshots above were made this way, from the app's own SwiftUI views.

## Credits & licenses

- **Quran text:** Tanzil Quran Text (Uthmani, v1.1), © Tanzil Project, CC BY 3.0, used verbatim —
  [tanzil.net](https://tanzil.net). Its notice is in `Resources/Licenses/Tanzil-Quran-Text-NOTICE.txt` and inside the JSON.
- **Fonts:** Amiri Quran and Amiri, © The Amiri Project Authors, SIL Open Font License 1.1.
- **Prayer-time model:** the same astronomical approach as PrayTimes.org and the `adhan` libraries, written from scratch here.
