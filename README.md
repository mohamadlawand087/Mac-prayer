<img src="docs/icon.png" width="128" alt="PrayerBar icon">

# PrayerBar

A macOS menu bar app that shows the next prayer beside the clock and changes colour as it gets closer.

## Install

```sh
brew install --cask mohamadlawand087/tap/prayerbar
```

Allow location and notifications when macOS asks, or choose a city by hand in Settings.

## Features

- Next prayer as a countdown or a time, turning green, amber then red as it approaches, with a pulse in the last minutes
- Today's times, Hijri date, Ishraq, midnight, last third of the night and Qibla bearing
- Offline calculation with 12 methods, standard or Hanafi Asr, and per-prayer minute adjustments
- Notifications, optional adhan audio (your own file, separate one for Fajr) and a Jumu'ah reminder
- Prayer log with streaks, Ramadan suhoor/iftar countdown, Arabic or English prayer names
- Optional sync to a "Prayer Times" calendar and Focus control through Shortcuts
- Iqamah times, a countdown to the end of the current prayer, and catch-up notices for alerts missed during sleep
- Sunnah fasting reminders and a tasbih counter
- Full Arabic interface, right-to-left with Arabic numerals
- Global hotkey: Control-Option-P

## Build from source

Requires macOS 13 or later and the Swift toolchain.

```sh
./build.sh run            # ad hoc signed build in build/PrayerBar.app
swift test                # unit tests (needs full Xcode for XCTest)
scripts/release.sh 2.0.1  # signed, notarized zip in dist/ (needs a Developer ID and Xcode)
scripts/release.sh 2.0.1 --publish  # the same, then the GitHub release and the Homebrew cask
```

Prayer times are calculated with [adhan-swift](https://github.com/batoulapps/adhan-swift).
