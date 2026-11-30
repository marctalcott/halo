# Halo

A tiny macOS menu-bar app that draws a colored border around the currently focused window.

## Build & install

```sh
./build.sh           # builds build/Halo.app
./build.sh install   # builds, copies to /Applications, and launches
```

Requires only the Xcode Command Line Tools (`xcode-select --install`). macOS 13+.

## First run

macOS will ask for **Accessibility** permission (System Settings → Privacy & Security →
Accessibility). Turn on "Halo". The border appears within a second of granting it.

> Because the app is ad-hoc signed, macOS treats each rebuild as a new app. After rebuilding,
> remove the old entry from the Accessibility list (–) and re-enable the new one.

## Menu-bar options

- Show Border (on/off) — or press **⌃⌥⌘B** (Control-Option-Command-B) from any app
- Color (presets or a custom color, including transparency)
- Thickness (2–14 pt)
- Corners (match your windows' corner radius)
- Glow (Off, Subtle, Medium, Strong)
- Launch at Login (works best once the app is in /Applications)

## How it works

- `Sources/FocusTracker.swift` uses the Accessibility API (`AXObserver`) to watch the frontmost
  app's focused window, and its move/resize/minimize events, plus a light 0.3 s fallback poll.
- `Sources/BorderWindow.swift` is a transparent, click-through, borderless window that draws a
  rounded outline just outside the focused window's frame.
- `Sources/main.swift` holds the menu-bar UI and saved settings (UserDefaults).

The border hides for minimized, full-screen, and hidden windows.

## App icon

The icon is drawn in code by `tools/make-icon.swift`. To change it, edit that file, then run:

```sh
swift tools/make-icon.swift   # regenerates Resources/AppIcon.icns
./build.sh install
```

## Author

Created by **Marc Talcott**. Halo was designed, built, and paid for by Marc Talcott
on personal time, with personal equipment and at personal expense, for personal use.

## License

Released under the [MIT License](LICENSE). Copyright (c) 2026 Marc Talcott.
Anyone is free to use, copy, modify, and redistribute it, for any purpose, at no cost.
