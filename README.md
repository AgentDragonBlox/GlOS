# GlOS 27

A Linux desktop made of glass, built on Arch Linux and Hyprland.

**Still being built and tested.** There is no version to download yet, and it has mostly been tried in virtual machines.

- Floating glass taskbar, start menu, search, Control Centre and gadgets, in Clear, Blue or Black, light or dark
- Its own Files, Settings, Terminal, Calendar, System monitor and Calculator
- An installer that can put it next to Windows, or divide the disk as you like, with Secure Boot on
- Disk lock, backup, firewall, virus scanner, printing, phone link, several desktops and screens
- Windows apps through Wine, with WebView2 from Microsoft for those that need it
- Touchscreen gestures, a keyboard on the screen, and a picture that turns with the laptop
- Rust, ready to use: `cargo new`, `cargo run`
- Its own sounds of glass and water
- No telemetry

## Updates

Every night a robot here takes the newest Arch and Hyprland, builds the glass for them and tries the whole desktop. Only what works is published under Releases, for computers that have GlOS. How that works, and how everything is built, is in [build/README.md](build/README.md).

## For people who make apps

How to give an app the glass, the colours and the sizes of GlOS, in any language: [docs/apps.md](docs/apps.md).

## Licence

GlOS's own code is under the GNU General Public License, version 3 or later: see [LICENSE](LICENSE). hyprglass (BSD-3-Clause), Quickshell (LGPL-3.0), shim, Limine and rEFInd keep their own licences, the map of the globe is from Natural Earth (public domain), and the names of the emoji are from Unicode (Unicode-3.0).

GlOS is not part of Arch Linux, Hyprland, Mozilla, Valve or Microsoft. Their names and logos belong to them.
