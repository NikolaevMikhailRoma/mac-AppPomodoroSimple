# Changelog

All notable changes, newest first. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added
- Mac, experimental: **⌃⌥P** controls the timer from any app: once starts or pauses, twice finishes work or skips a break. Off until turned on in **Settings → Experimental**.
- Mac: Start / Pause in the menu bar icon's right-click menu.

### Changed
- Pairing with a phone or a Mac moved from **Settings → Devices** to **Settings → Experimental**, on the Mac, iPhone and Android.
- Mac: the settings window is taller.
- Mac: events added to Google Calendar have no notifications.

## [0.4.0] — 2026-12-01

### Added
- Mac, experimental: each finished work interval can become an event in your primary Google Calendar, with your title and colour, in **Settings → Experimental**, after connecting a Google account there in the browser. The day's work intervals go back to back from 12:00, an hour each, whenever they were done: the first is 12:00–13:00, the third 14:00–15:00.

### Fixed
- Mac: letting go of the volume slider plays the sound every time, even while the previous one still plays.

### Known issues
- Mac, after an update: macOS asks for the login keychain password when a paired phone first connects after the app starts, sometimes twice in a row, and when the first event goes to Google Calendar. It asks again after every launch of the app until access is granted.
- Google Calendar: Google warns that the app isn't verified (choose **Advanced → Go to Pomodoro**), and at most 100 Google accounts can connect until it is.

## [0.3.1] — 2026-10-25

### Changed
- The iPhone and Android settings look like the Mac's.
- Android uses the Inter font.
- Choosing a sound or letting go of the volume slider plays the sound on the Mac too, as on the phones.
- Smaller Mac and iPhone apps.
- The Mac app takes about a third less memory: the settings window is made when opened and let go when closed.
- The running timer ticks once a second instead of four times: on the Mac it takes a quarter of the processor time.
- The Android app is signed with its own key instead of the debug one.

### Added
- `./build.sh` and `./install.sh`.

## [0.3.0] — 2026-10-24

### Added
- iPhone version (experimental). Tested on an iPhone 12 mini.
- Sync between the Mac and the phones (experimental), over the one Wi-Fi; everything is encrypted.

## [0.2.0] — 2026-10-23

### Added
- Android version, for Android 8 and newer: design and settings the same.
- On Android the interval ends on time even when the app is closed or the phone is asleep, with a sound and a notification.
- On Android the running timer stays in the notification shade with a pause/resume button, and as an icon in the status bar.

The macOS app is unchanged apart from the version number.

## [0.1.2] — 2026-10-10

### Fixed
- The app no longer crashes on launch on a Mac other than the one it was built on.

## [0.1.1] — 2026-10-04

### Changed
- Skipping a work interval counts it.
- Durations are capped at 59:59, with a hint when the typed value is over the limit.
- The ring handle stops at 12 o'clock instead of wrapping around.

### Fixed
- A second copy of the app no longer starts next to the running one.

## [0.1.0] — 2026-08-31

### Added
- First release: menu bar timer with a popover ring, work and break intervals, settings window.

[Unreleased]: https://github.com/NikolaevMikhailRoma/mac-AppPomodoroSimple/compare/v0.4.0...HEAD
[0.4.0]: https://github.com/NikolaevMikhailRoma/mac-AppPomodoroSimple/compare/v0.3.1...v0.4.0
[0.3.1]: https://github.com/NikolaevMikhailRoma/mac-AppPomodoroSimple/compare/v0.3.0...v0.3.1
[0.3.0]: https://github.com/NikolaevMikhailRoma/mac-AppPomodoroSimple/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/NikolaevMikhailRoma/mac-AppPomodoroSimple/compare/v0.1.2...v0.2.0
[0.1.2]: https://github.com/NikolaevMikhailRoma/mac-AppPomodoroSimple/compare/v0.1.1...v0.1.2
[0.1.1]: https://github.com/NikolaevMikhailRoma/mac-AppPomodoroSimple/compare/v0.1.0...v0.1.1
[0.1.0]: https://github.com/NikolaevMikhailRoma/mac-AppPomodoroSimple/releases/tag/v0.1.0
