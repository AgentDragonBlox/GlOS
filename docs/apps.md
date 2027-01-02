# Making an app that belongs on GlOS

For people who write apps, in any language. It says how to get the glass, which colours and sizes GlOS uses, and how an app fits in with the taskbar, messages, files and hardware.

![A sample window on GlOS, in clear glass by day](apps-day.jpg)

*Two sample windows. The left one is made with the GlOS pieces, the right one with GTK. The readings are made up.*

- [Which way suits you](#which-way-suits-you)
- [Any toolkit: a page on glass](#any-toolkit-a-page-on-glass)
- [Qt Quick: the GlOS pieces](#qt-quick-the-glos-pieces)
- [Following what the person chose](#following-what-the-person-chose)
- [Colours](#colours)
- [Sizes](#sizes)
- [How it should feel](#how-it-should-feel)
- [Name, icon and desktop file](#name-icon-and-desktop-file)
- [Messages, the tray, files and start-up](#messages-the-tray-files-and-start-up)
- [Apps that control the hardware](#apps-that-control-the-hardware)
- [Packaging](#packaging)
- [What is not possible](#what-is-not-possible)
- [Before you publish](#before-you-publish)

## Which way suits you

| | You write in | You get | Work |
|---|---|---|---|
| **1. Do nothing** | anything | A glass frame with a title and buttons around your window | None |
| **2. A page on glass** | anything that can have a see-through window: GTK, Qt, egui, Flutter and others | Glass around and behind your page, in your own toolkit | A few lines, and the colours |
| **3. The GlOS pieces** | Qt 6 with Qt Quick (QML) | The same windows, buttons and menus as GlOS's own apps | A new front end |

Most existing apps want the second one. The third is for new apps, or when you want to write the front end again.

GlOS draws the glass itself. Never draw your own: no blurred pictures of the screen, no fake reflections. It would not match, and it costs battery.

## Any toolkit: a page on glass

Three things make it work:

1. **The window is see-through.** Ask your toolkit for a transparent window, and clear it to nothing (0, 0, 0, 0) before you draw.
2. **GlOS draws the frame.** Leave the window's frame ("decorations") to the desktop. Do not draw your own title bar.
3. **You draw a page.** One filled rectangle, 10 from every edge, with corners of 13. Everything to read or click stands on it.

Where you draw nothing, there is real glass. Do not put small text straight on it.

**Qt Quick without the GlOS pieces**

```qml
import QtQuick

Window {
    title: "My app"
    width: 420; height: 260
    visible: true
    color: "transparent"

    Rectangle {
        anchors { fill: parent; margins: 10 }
        radius: 13
        color: "#fbfeff"
        Text { anchors.centerIn: parent; text: "A page on glass"; color: "#04203a" }
    }
}
```

**GTK 4**

```css
window { background: transparent; }
.page  { background: #fbfeff; color: #04203a; border-radius: 13px; margin: 10px; }
```

**Rust with egui (eframe 0.37)**

```rust
// where the window is made
let window = egui::ViewportBuilder::default()
    .with_title("My app")
    .with_app_id("io.example.MyApp")
    .with_transparent(true);

// in impl eframe::App
fn clear_color(&self, _: &egui::Visuals) -> [f32; 4] { [0.0; 4] }

// around everything you draw
let page = egui::Frame::new()
    .fill(Color32::from_rgb(0xfb, 0xfe, 0xff))
    .corner_radius(13)
    .inner_margin(20)
    .outer_margin(10);
egui::CentralPanel::default().frame(page).show(ui, |ui| { /* your app */ });
```

Apps with a header of their own, as GNOME apps have, keep it. GlOS puts its window buttons there.

*Tried on GlOS: Qt Quick and GTK 4. The Rust lines have only been checked by the compiler.*

## Qt Quick: the GlOS pieces

The package is `glos-ui` and is on every GlOS. Its licence is the GNU GPL, version 3 or later, so an app that uses it needs a licence that goes with that. It is still at version 0: names can change, so say in your package which version you tried.

### The smallest window

Save this as `hello.qml`:

```qml
import GlOS
import QtQuick

AppWindow {
    title: "Hello"
    width: 480; height: 320
    visible: true
    paper: true      // a page to read on. Without it the middle is frosted glass
    paneLeft: 10     // where the page starts. 190, the usual, leaves room for a side bar
    paneBottom: 10   // 58, the usual, leaves room for a row of buttons below

    PageText { anchors.centerIn: parent; size: 20; text: "Hello, glass" }
}
```

And open it, with nothing to build:

```sh
qml6 hello.qml
```

It follows clear, blue and black, day and night, text size and the kind of window buttons by itself.

### A window with a side bar

What you write inside `AppWindow` lands on the page. What belongs on the glass around it goes into `frame`:

```qml
AppWindow {
    id: win
    title: "My app"
    width: 720; height: 470
    visible: true
    paper: true
    readonly property bool thin: width < 600 // then the side bar shows only its icons
    paneLeft: thin ? 57 : 166
    paneBottom: 10
    property string at: "Power"

    frame: [
        GlassText { x: 18; y: 9; width: 200; height: 34; size: 14; weight: Font.DemiBold; text: win.title },
        GlassKey {
            x: win.width - 150; y: 11
            name: "More"; size: 18; thick: 3.4; path: Icons.more
            onUsed: menu.show([
                { name: "About", go: () => ask.show("My app", "Version 1.0", [{ name: "OK", blue: true }]) },
                { name: "Close", key: "Ctrl+Q", line: true, go: () => win.close() }
            ], win.width - 210, 46)
        },
        Column {
            x: 10; y: 52; width: win.thin ? 38 : 147
            spacing: 2
            RailRow { name: "Power"; path: Icons.heat; tile: "#c96a10"; small: win.thin; chosen: win.at === name; onUsed: win.at = name }
            RailRow { name: "Battery"; path: Icons.bat; tile: "#2b9248"; small: win.thin; chosen: win.at === name; onUsed: win.at = name }
        },
        Acts { id: menu },
        Ask { id: ask }
    ]

    Column {
        x: 20; y: 16; width: parent.width - 40
        spacing: 12
        PageText { size: 20; strong: true; text: win.at }
        Rectangle { // a card with one setting
            width: parent.width; height: 50; radius: 13; color: Tone.card
            PageText { x: 14; anchors.verticalCenter: parent.verticalCenter; strong: true; text: "Mode" }
            Choice {
                anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                name: "Mode"
                options: ["Saver", "Balanced", "Fast"]
                value: "Balanced"
                onPicked: v => value = v
            }
        }
    }
}
```

### The pieces

| Piece | What it is | What you set |
|---|---|---|
| `AppWindow` | The window | `paper`, `paneLeft`, `paneTop`, `paneBottom`, `frame`, `noButtons` |
| `PageText` | Words on the page | `text`, `size` (13), `strong`, `faint` |
| `GlassText` | Words on the glass | `text`, `size`, `weight` |
| `PageButton` | A button on the page | `name`, `blue` for the main one, `onUsed` |
| `GlassButton` | A button on the glass | `name`, `blue`, `onUsed` |
| `GlassKey` | A round icon button on the glass | `name`, `path`, `size`, `thick`, `onUsed` |
| `BackButton` | Back, at the top left | `name`, `onUsed` |
| `RailRow` | One line of the side bar | `name`, `path`, `tile`, `chosen`, `small`, `onUsed` |
| `Flip` | On or off | `name`, `on`, `onUsed` |
| `Choice` | A few choices, one picked | `name`, `options`, `value`, `onPicked` |
| `Range` | A slider from 0 to 100 | `name`, `value`, `now` (the words beside it), `step`, `onMoved` |
| `Field` | Something to type in | `hint`, `text`, `secret`, `onPage`, `onAccepted` |
| `Acts` | A menu | `show([{ name, go, key, tick, off, line }], x, y)` |
| `Ask` | A question in the window | `show(title, text, [{ name, blue, go }])`, `careful` |
| `ScrollMark` | The scroll bar | `view` |
| `Glyph` | One line icon | `path`, `size`, `thick`, `color` |
| `Press` | The base of everything above that can be pressed | `name`, `onUsed` |

`Flip` does not change itself: change your value in `onUsed`, and bind `on` to it. `name` is also what a screen reader says, so always set it. With `careful`, Enter picks the first answer, for a question whose answer cannot be taken back.

Three helpers are always there: `Tone` has the colours, `Look` what the person chose (`Look.night`, `Look.black`, `Look.blue`), and `Icons` the line icons. Look through the names in [Icons.qml](../build/packages/glos-ui/Icons.qml).

### In a real app

In `main.cpp`, before the app is made:

```cpp
qunsetenv("QT_QPA_PLATFORMTHEME");   // this is how GlOS colours other Qt apps; the pieces have their colours already
QGuiApplication app(argc, argv);
app.setDesktopFileName("io.example.MyApp");   // the name of your .desktop file
```

CMake warns that the plugin `glosuiplugin` "will not be linked". That is fine: it is found when the app starts.

Before hyprglass 1.3.0-34, GlOS thought such windows from other makers were always maximised. Ask for that version or a newer one in your package.

## Following what the person chose

Day and night work as on other desktops: the setting `org.freedesktop.appearance` `color-scheme` of the desktop portal. Most toolkits follow it already.

For the kind of glass and the size of text, read this file. It is plain JSON:

```text
~/.config/glos/settings.json
```

| Key | Values | If it is missing |
|---|---|---|
| `glass` | `"clear"`, `"blue"`, `"black"` | `"clear"` |
| `night` | `true`, `false` | `false` |
| `textSize` | percent; GlOS uses 80 to 150 | `100` |
| `lessMotion` | `true`, `false` | `false` |
| `clock12` | `true`, `false` | go by the language |
| `buttons` | `"glass"`, `"lights"` | `"glass"` |

Only read it. If the file is not there, your app is not on GlOS and keeps its usual look. The file is replaced when something changes, so watch the folder and not the file, or read it again about once a second while your window is open.

## Colours

By day all three kinds of glass have the same page:

| | Day | Night, clear | Night, blue | Night, black |
|---|---|---|---|---|
| Page | `#fbfeff` | `rgba(11, 13, 17, 0.72)` | `#0c1c31` | `#14171d` |
| Card | `#e8f4fb` | `rgba(255, 255, 255, 0.08)` | `#172b45` | `#22262e` |
| Text | `#04203a` | `#eef8ff` | `#eef8ff` | `#eef8ff` |
| Quiet text | `#456480` | `#b9c3cc` | `#a9c4dc` | `#a9c4dc` |
| Line | `rgba(0, 60, 120, 0.16)` | `rgba(255, 255, 255, 0.14)` | the same | the same |
| Well, for the groove of a slider | `rgba(0, 70, 130, 0.17)` | `rgba(0, 0, 0, 0.42)` | `rgba(3, 12, 28, 0.60)` | the same as blue |
| Something is wrong | `#b3261e` | `#ffb4bf` | `#ffb4bf` | `#ffb4bf` |

Words and icons straight on the glass, such as in a side bar, are `#04203a` by day and `#f4faff` at night. Black glass is dark by day too, so there they are always `#f4faff`.

In clear glass at night the page lets a little through, and how much depends on a setting. 0.72 is a good fixed value.

Blue is for what can be used or is chosen:

| | |
|---|---|
| The main button | `#2f8fe0` at the top, `#1470c4` to `#0a5fb0` in the middle, `#1c80d2` at the bottom, white words. One flat colour: `#1470c4` |
| A filled slider | `#8fe4ff` to `#2f9fee`, left to right |
| The ring around what has the keyboard | `#4aa8ee`, 2 wide |

Tiles in the side bar have one plain colour each, with a white icon: `#1c86e0` `#3d63d8` `#1a9a8a` `#c96a10` `#d63c6c` `#b8453a` `#2b9248` `#0f95b5` `#7a4fd6` `#a8720c` `#5a62c8`.

![The same windows in black glass at night](apps-black.jpg)

*Black glass at night. The left window follows by itself. The right one does not read the setting, and shows why it should.*

## Sizes

In units of the toolkit, not in dots of the screen. GlOS enlarges everything for fine screens.

| | |
|---|---|
| Corners of a window | 22, drawn by GlOS |
| Corners of the page and of cards | 13 |
| Glass around the page | 10 |
| Page inside an `AppWindow` starts | 52 from the top |
| Side bar | 10 from the left, 147 to 170 wide, lines 31 high |
| Space at the sides of a page | 20 |
| Space between cards | 12 |
| A line in a card | 42 high, 50 with a second line of words |
| A button | 28 high, round ends |
| Widest a page of settings gets | 720, then it stays in the middle |
| A usual window | 720 to 800 wide |
| Narrow window | below 600 the side bar shows only icons |

The typeface is Inter, and JetBrains Mono for code. Words are 13, a page's title 20 and half bold, a window's title 14 and half bold. Multiply by the person's text size, and let the height of things grow with it.

## How it should feel

- **Glass around, page inside.** Glass is for frames, side bars, menus and buttons. What people read stands on a solid page.
- **Only what is needed.** No sentence that repeats the title. No tips that are always there.
- **Plain words.** "Stop charging at 80%", not "Battery conservation threshold". Button names say what they do: "Delete", not "OK".
- **Do it at once.** A switch works when it is switched, without "Apply". When something cannot be undone, ask first.
- **If it is not there, leave it out.** A laptop without a keyboard light has no page for it. No grey lines that can never be used.
- **Say what went wrong** in a sentence, and show the value that really counts now.
- **Quiet.** No slanted streaks of light, no glow that moves for no reason, no sounds for clicks.
- **Nothing in the background** that nobody looks at. Stop measuring and drawing while the window is hidden or minimised.
- **Everything works with the keyboard,** and it can be seen where you are.

## Name, icon and desktop file

One name holds it all together. Choose an id, such as `io.example.MyApp`, and use it in all of these:

| Where | |
|---|---|
| The window | The app id (Wayland) or class (X11) |
| `/usr/share/applications/io.example.MyApp.desktop` | The file name, and `StartupWMClass=` inside |
| `/usr/share/icons/hicolor/scalable/apps/io.example.MyApp.svg` | The file name, and `Icon=` in the desktop file |

If they differ, the taskbar shows a blank page instead of your icon.

```ini
[Desktop Entry]
Type=Application
Name=My app
Comment=What it does, in a few words
Exec=my-app
Icon=io.example.MyApp
Categories=Settings;HardwareSettings;
Keywords=words;people;search;for;
StartupWMClass=io.example.MyApp
```

`Actions=` in this file are shown when somebody right-clicks the app on the taskbar, the first four of them.

**The icon** is an SVG, or a PNG of at least 256 × 256. To match GlOS: one simple thing in white or a few clear colours, on a shape that is lit from above, with a soft glossy upper half. No text in it.

## Messages, the tray, files and start-up

- **Messages** go the usual way (`org.freedesktop.Notifications`, `notify-send`, or what your toolkit has). Words only, without HTML. Up to two buttons, and a picture. They stay 7 seconds, or as long as you ask for, from 3 to 30. Give the hint `desktop-entry` with your app id, and `transient` for those that need not be kept. Use the id you got back to replace a message instead of sending a second one.
- **The tray**: a StatusNotifierItem appears in the drop of glass beside the clock, with your menu. Use it only if your app goes on working without a window.
- **Opening, saving and printing**: use the desktop portal, which most toolkits do by themselves. GlOS then shows its own glass window for it.
- **Start with the computer**: a desktop file in `~/.config/autostart`. People can switch it off in Settings.
- **The Copilot key**: it does nothing on GlOS until an app takes it. Ask the person first, for example with a switch in your settings. An empty text gives it back.

```sh
glos-set copilotKey "my-app --show"
```

- **Other shortcuts for the whole desktop**: apps cannot take keys for themselves. Offer a command, such as `my-app --next`. Whoever wants a key for it adds a line to `/etc/glos/own.lua` and starts the computer again, or runs `hyprctl reload`:

```lua
hl.bind("SUPER + F8", hl.dsp.exec_cmd("my-app --next"))
```

## Apps that control the hardware

Work with GlOS and not against it. Two programs that both set the same thing undo each other.

| What | How |
|---|---|
| **Saver, Balanced, Fast** | power-profiles-daemon: `org.freedesktop.UPower.PowerProfiles` on the system bus. `ActiveProfile` is `power-saver`, `balanced` or `performance`; `Profiles` says which this computer has. No password. Listen to `PropertiesChanged`, as the person can change it on the taskbar too. |
| **Modes beyond those three** | Some laptops have `max-power` and `custom` in `/sys/firmware/acpi/platform_profile`. Write that file through your own helper. GlOS notices: `max-power` counts as Fast, and with `custom` none of the three is marked. When the battery is low GlOS goes to Saver, and afterwards back to one of the three, so set yours again then. |
| **Light under the keys, screen brightness** | logind: `SetBrightness` of your session, with `leds` or `backlight`, the name and the value. No password. |
| **Pop-ups for volume, brightness and keyboard light** | GlOS shows them already. Do not show a second one. |
| **Stop charging at 80%** | GlOS has it under Settings > Battery, where the computer has `charge_control_end_threshold`. It then sets `charge_types` to `Custom`, and does so again at every start. If you find `Custom`, say so and open Settings instead of changing it. |
| **Speed and size of the screen** | `glos-screen`, see below. `hyprctl keyword monitor` does not work on GlOS. |
| **Heat, fans, battery** | Read `/sys/class/hwmon` and `/sys/class/power_supply`. Needs no rights. Every 2 seconds is enough, and only while somebody looks. |

**The screen.** `glos-screen` alone tells about every screen as JSON: `name`, `laptop`, `width`, `height`, `rate`, `rates` and `sizes`. These change the laptop's own screen, and Settings shows the new value:

```sh
glos-screen rate 60
```

```sh
glos-screen size 1920x1200
```

Another screen is named at the end: `glos-screen rate 60 HDMI-A-1`. It answers 0 when it went well, and says why on the error output when not. The change stays after a restart.

To open a page of Settings:

```sh
glos-settings Battery
```

**Things only the system may write.** Never run your window as root. Put the writing into a small program of its own, started through `pkexec` with your own polkit policy. Let it take only fixed names and check every value, never a path or a command from outside.

**USB and keyboard lights.** A udev rule with `TAG+="uaccess"` gives the person at the computer access, without root.

## Packaging

GlOS takes Arch packages. People can also get Flatpaks from its app store; the GlOS pieces do not work inside a Flatpak, a page on glass should.

**Rust** is part of GlOS, with `cargo`, `rustfmt` and `clippy`. It came with glos-system 0.14.0. What `cargo install` puts in place is found by its name.

A `PKGBUILD` for an app with the GlOS pieces:

```bash
pkgname=my-app
pkgver=1.0
pkgrel=1
pkgdesc='What it does, in a few words'
arch=(x86_64)
license=(GPL-3.0-or-later)
depends=('glos-ui>=0.14.4' 'hyprglass>=1.3.0-34' qt6-base qt6-declarative)
makedepends=(cmake)
source=("https://example.org/$pkgname-$pkgver.tar.gz")
sha256sums=(SKIP) # put the real one here: updpkgsums writes it

build() {
	cmake -S "$pkgname-$pkgver" -B out -DCMAKE_BUILD_TYPE=None -DCMAKE_INSTALL_PREFIX=/usr
	cmake --build out
}

package() {
	DESTDIR="$pkgdir" cmake --install out
}
```

The tools for it, once:

```sh
sudo pacman -S --needed base-devel git
```

```sh
makepkg -s
```

```sh
sudo pacman -U my-app-1.0-1-x86_64.pkg.tar.zst
```

`glos-screen`, the Copilot key and the two extra power modes came with glos-shell 0.26.2. Look whether the command is there before you use it.

An app without the GlOS pieces should not ask for `glos-ui` or `hyprglass`. Then it also runs on other Linux desktops, with its usual look.

## What is not possible

- Adding a gadget, a page in Settings or a tile in the Control Centre. Only GlOS itself can do that for now.
- Changing the taskbar or the glass of other windows.
- Choosing where your window appears. GlOS opens it in the middle. It does not remember the size from last time either, so keep that yourself and ask for it at the start.

## Before you publish

- [ ] By day and at night, in clear, blue and black
- [ ] Text at 80% and at 150%
- [ ] The smallest window and the whole screen
- [ ] With the keyboard alone
- [ ] The right icon on the taskbar and in the start menu
- [ ] On a computer that lacks some of the hardware
- [ ] No work going on while the window is hidden
