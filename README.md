# Halo

A tiny macOS menu-bar app that draws a colored border around the currently focused window.

## Install

On any Mac running macOS 13 or later:

```sh
git clone https://github.com/marctalcott/halo.git
cd halo
./build.sh
```

That one command:

1. Installs Apple's Command Line Tools if they're missing (re-run `./build.sh` when the installer finishes).
2. Creates a private "Halo Local Signing" certificate in your keychain the first time
   (macOS asks for your password once). This lets macOS remember Halo's permissions
   across rebuilds.
3. Builds Halo, installs it to `/Applications`, and launches it.

Then turn on **Halo** in System Settings → Privacy & Security → **Accessibility**.
The border appears within a second. Halo also sets itself to launch at login.

> Downloaded the ZIP from GitHub instead of cloning? Run `zsh build.sh` from the unzipped folder.

To build without installing: `./build.sh --no-install` (output goes to `build/Halo.app`).

## Menu-bar options

- Show Border (on/off) — or press **⌃⌥⌘B** (Control-Option-Command-B) from any app
- Keyboard Shortcut (change the toggle shortcut, reset it to ⌃⌥⌘B, or turn it off)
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
./build.sh
```

## Author

Created by **Marc Talcott**. Halo was designed, built, and paid for by Marc Talcott
on personal time, with personal equipment and at personal expense, for personal use.

## License

Released under the [MIT License](LICENSE). Copyright (c) 2026 Marc Talcott.
Anyone is free to use, copy, modify, and redistribute it, for any purpose, at no cost.
