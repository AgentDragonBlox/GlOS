# Building the GlOS test bench

Everything happens in a virtual machine, kept in `D:\GlOS-VM` unless `-Folder` names another place.

Before the first run, `archlinux-2026.12.01-x86_64.iso` has to be in that folder. The script checks it against Arch's official checksum.

`-Small` builds it with less memory, and `-Day 2026/12/29` with the Arch packages of one tested day. The two keys further down ("The key" and "Two keys") have to be put into it as `~/.glos-start-key` and `~/.glos-update-key`.

| To do this | Run this in PowerShell |
|---|---|
| Build the whole test bench from nothing | `.\build.ps1` |
| Rebuild only our packages after a change | `.\build.ps1 -PackagesOnly` |

## If it says there is no 3D

The virtual machine uses 8 GB of memory, plus some for graphics. When Windows runs short, VMware turns 3D off and Hyprland cannot start. Close a browser or a game, shut the machine down and start it again.

## What is here

| Folder | What it does |
|---|---|
| `vm` | Installs Arch on the virtual disk |
| `packages/hyprglass` | The glass plugin 1.3.0, changed to bend the way the drawing does, with a smaller bend for the taskbar (`glos.patch`). It also draws the frames and buttons of other apps' windows, bends the glass while a window wobbles, does the genie effect and stands windows up for Flip 3D |
| `packages/quickshell` | Quickshell 0.3.2, which draws the desktop. Only used while Arch's own is not built for the newest Qt |
| `packages/glos-system` | Earlier versions, the start-up menu, the boot screen and the choice of graphics drivers. Also printing: `glos-printer` sets the print service up and gets the driver of an older USB printer, and `glos.convs` turns pages into dots without Ghostscript |
| `art` | Draws the pictures of the boot screen and the start-up menu: `python boot.py` |
| `packages/glos-ui` | What every GlOS app is made of: the glass window, the hover light, the three glass styles and the settings file |
| `packages/glos-shell` | The desktop: taskbar, start menu, search, Control Centre, gadgets and messages. `glass.lua` holds the glass settings for all six looks, `desktop.lua` the menus and shortcuts, `windows.lua` everything windows do: snapping, tiling, full screen, minimising and the open windows view. It also asks Firefox to leave its title bar to the desktop. The sign-in and the lock screen are here too, and what a 2-in-1 needs: turning the picture (`Fold.qml`, `screen.lua`), the keyboard on the screen (`KeysBoard.qml`, `KeysPad.qml`) and the fingerprint reader (`Fingers.qml`, `glos-finger`) |
| `packages/glos-apps` | Files, Terminal, Calculator, System monitor, Calendar, Print and Scan, one program with many names. `glos-picker` is Files and Print again, for when another app opens, saves or prints something. `mimeapps.list` says which app opens what. The tests run during the build. `glos` is the helper people use in Terminal |
| `packages/glos-windows` | Windows apps: Wine, DXVK and a place of its own for each app. The window that asks is in `glos-apps` |
| `packages/glos-games` | Steam and what it needs, apart from the rest so it can be left out. Proton comes with Steam |
| `packages/glos-start` | What a computer starts from: Secure Boot, the choice between GlOS and Windows, and the start-up menu |
| `packages/glos-installer` | The installer: its windows, and `glos-install`, which does the work and is the only part that may touch a disk. Only the USB stick has it |
| `iso` | Makes the image for a USB stick. A second one on the same day: `GLOS_AGAIN=2` |
| `robot` | The nightly update robot, its keys and its test of the desktop. See "Updates" |
| `ours` | Our own packages, signed by you. The robot takes GlOS's own changes from here, and nothing that is not in the signed list |
| `packages/glos-testbench` | Sets the size of the screen, adds Firefox and a few shortcuts for testing. It also shortens a wait of VMware's drive (`61-vmware-disk.rules`) |

Settings itself is in `glos-shell` (`Set*.qml`, opened with `glos-settings`, or `glos-settings Display` for a page). Changes that need the owner's password go through `glos-admin`. Reminders from the calendar are in `Reminders.qml`, and the message about a USB stick is in `Sticks.qml`.

## The image for a USB stick

It is made inside the test machine, from packages that are already there. Copy `iso` to the test machine (it needs `mtools` and `libisoburn`; `vm/install.sh` installs them) and run `sudo ./make.sh` in it. The image and its checksum end up in `/var/tmp/glos-iso/out`. It takes about five minutes. For a quick try, `sudo LEVEL=3 ./make.sh refresh extra image` takes only what changed.

| Part | What it is |
|---|---|
| `system.img` | GlOS as it will be on the disk. The installer copies it as it is, so installing needs no internet |
| `extra.img` | What only the stick has: the installer, somebody who is signed in already, and NVIDIA's drivers |
| `boot` | Finds the stick by a mark only this image has, and starts the two above. Changes stay in memory |

- `GLOS_DAY=<folder of a day>` makes the image from exactly what the robot tried that night. It also needs `GLOS_OWNER`, the folder with your key.
- The start menu of the stick has two spare lines: one with simple graphics, for a screen that stays black, and one that shows what it does.
- The globe for the time zone is `Globe.qml` with `globe.frag`. Its map comes from Natural Earth (public domain), made by `globe-map.py`; the borders are drawn as Natural Earth has them. `globe-more.json` adds well-known cities, so a click in a large country finds the right clock.
- Pinned apps are kept in `settings.json` as `barPins` and `startPins`. Without them, the standard ones show.
- The installer checks the whole stick before it offers to erase anything. It never offers the stick itself, nor anything plugged in from outside.
- What an install did is in `/var/lib/glos/install.log` on the new computer.
- The installer can use the largest free piece of a disk, the two parts of an older GlOS, or a whole disk. It picks the first by itself, but never something that erases. In a free piece it adds two parts, checks that all the others are the same as before, and takes its own two out again if anything goes wrong.
- **Dividing by hand** (`InstallHand.qml`, way `hand`): people erase parts and set how much GlOS gets, always at the end of the free room. What starts or repairs Windows cannot be erased while a Windows stays. The window only asks; `glos-install` looks at every answer again and refuses what does not fit. If it fails before anything is written into the new parts, the old table comes back.

## How a computer starts GlOS

All of it is in `packages/glos-start`. `glos-start` puts the files in place and looks for Windows at every start.

| File on the start-up part | What it is |
|---|---|
| `EFI/BOOT/BOOTX64.EFI` | shim, from Fedora and signed by Microsoft. Secure Boot starts it, and it starts the next one |
| `EFI/BOOT/grubx64.efi` | With Windows on the computer: rEFInd, the choice. Without: Limine, the menu of GlOS. The name is the only one shim looks for |
| `EFI/BOOT/mmx64.efi` | Asks once whether the GlOS key may be trusted |
| `EFI/GlOS` | Limine, when there is a choice before it |

- **The key.** Our programs are signed with one key. Its secret half is `~/.glos-start-key` in the test machine. Never put it in the project, an image or a message. If it gets lost, every computer has to approve a new one.
- **What is checked.** Secure Boot checks these programs, and on the USB stick the kernel too. On an installed GlOS, Limine does not check the kernel. That belongs with the disk lock.
- **Windows** is not started from here. The choice tells the computer to start Windows next and restarts, so BitLocker sees nothing unusual.
- **The clock.** With Windows on the computer, GlOS keeps the hardware clock on local time, as Windows does. It is marked as `LOCAL` in `/etc/adjtime`, and then systemd only reads it. Without that mark, the kernel writes UTC into it within seconds of being online. So the stick carries the mark as well, although it runs on UTC. `glos-clock` in `glos-system` does the same once for a Windows that came later, and puts a clock right that shows UTC. After that it never writes: Windows changes the clock for summer time itself, and a second change would make it an hour wrong. So without internet, GlOS can be an hour off after such a change until Windows has been started.
- **When an installation fails**, a trap in `glos-install` takes our two parts out again. What it needs must not be `local`: bash 5.3 has thrown those away by the time the trap runs.

## Gadgets

A new desktop has none. `Shelf.qml` knows which are there, where and how large, and keeps that as `gadgetList` in the settings. It also lines them up and lets them make room for each other.

- **The mouse** on a gadget is handled by `GadgetHands.qml`, which lies on the wallpaper. The wallpaper stays still, so a gadget follows the pointer exactly. Only buttons on a gadget take the mouse themselves.
- **Resizing** happens from the corner that points to the middle of the screen. Hyprland moves a surface before its new picture is there, which made the other edge jump. `holdGadget` in `glos.patch` keeps it still.
- **The menu** of a right click is `DesktopMenu.qml`. It shares its rows (`MenuRows.qml`) with the menu of the taskbar.

## How much work the glass may be

The code is `Ease.cpp` in `packages/hyprglass/glos.patch`. `glos_ease` in `glass.lua` tells it what the person chose.

| Level | What changes |
|---|---|
| 0 | Nothing: the full glass |
| 1 | Glass that stands still follows what moves behind it 12 times a second |
| 2 | Also a coarser picture behind the glass, without the colours at the bend |
| 3 | The glass shows the wallpaper and never the windows behind it. Also used on battery |

- **Redrawing.** Each piece of glass remembers what lies behind it, and redraws only when that changed. Before this, any window that moved made all glass redraw.
- **Late frames.** A frame is late when it takes more than 1.6 refreshes to reach the screen, or when the graphics chip says it is still busy with it by then. When late frames fill more than 35% of the last 0.7 seconds, the glass goes down one level. After 6 seconds without one it goes up a level. If that was too early, it waits twice as long the next time. The first 12 seconds after signing in do not count.
- **A virtual screen** shows every frame at once and has no real pace, so there only the chip's word and slow drawing count.
- **To look:** `hyprctl hyprglass stats` shows the level, the last changes and why. `hyprctl eval 'hl.plugin.glos.ease({ auto = false, least = 3 })'` holds a level.
- **Where glass appears** is `glassWhere` in the settings file, read by `AppWindow.qml`.

## Icons on the desktop and the Trash

- **Right click:** a folder or file offers Open and Move to trash. An app also offers Remove from desktop, which leaves the app installed, and Uninstall, which opens Settings, Apps with the question at that app (`glos-settings Apps <name of its desktop file>`).
- **Trash** is the first icon and can be hidden (`deskTrash`). Emptying goes through Files (`glos-files --empty`), which asks first.
- **Steam** can be uninstalled. `glos-games` goes with it, and its button leaves the taskbar and the start menu. Settings, Apps then offers to get it back. Nothing may depend on `glos-games`, or this stops working.
- **Emptying** also has a button in the top row of Files while the Trash is open and holds something.
- **To check:** after uninstalling, `xdg-user-dirs` must still be there. It came with Steam, but GlOS needs it for Documents and the like.

## Our apps in large windows

- **Settings** keeps its cards in a column of 720 to 1000. Anything drawn in a card must take its width from the card, never from the page.
- **Calendar** gets a wider side list, and the year shows numbers instead of dots. **Calculator** grows its keys and signs together. **Files** as a list adds the day of the last change. **System monitor** gets a taller graph. With two or more graphics cards in use, each has its own graph, and the list says which card an app works on. NVIDIA cards are asked less often once they have nothing to do, and never while they sleep, so that they can fall asleep. **Files** lists the volumes under This computer, from the middle of its side list down.
- **What lies on the desktop** stays there behind a window that fills the screen, and shows through its glass.
- **To check:** full screen, a half, a quarter, and Settings, Display, "Small", which gives 1920 by 1080.

## Other drives

Files lists the drives of Windows and other systems inside the computer, next to sticks. `glos-drive` in glos-system opens and closes them for the person who is signed in, and udisks does the work.

- **Which ones.** `Computer::look` in `folder.cpp`: every kind Linux can read, but not the parts for starting and repairing, and none of GlOS. A locked drive and what is in it are one entry.
- **No password for the owner.** `50-glos-drives.rules` allows it for people in `wheel` who sit at the computer. So whoever uses the owner's unlocked desktop can read an unlocked Windows drive.
- **A sleeping Windows.** After Fast Startup or hibernation, Windows still has its drives in mind, and a change by Linux destroys files. `glos-drive-look` reads the journal of NTFS and `hiberfil.sys`, and one sign on any drive inside the computer makes them all read-only. The Recovery part does not count: Windows leaves it alone, and a badly closed one would keep every drive read-only for good. The `ntfs3` driver does not look at this at all. It needs to be root to read a drive, and says one word.
- **A damaged drive** (it was not closed properly) opens for reading. Only Windows can repair it.
- **Locked ones.** BitLocker and the lock of Linux go through `udisksctl unlock`. The password goes through a pipe, never on the command line.
- **Rights.** What Windows made can be changed by whoever opened the drive. Files that another Linux's administrator made there keep that owner, so they can only be read.
- **Names.** `mount_options.conf` refuses names that Windows cannot open.
- **Tested** with NTFS made by ntfsprogs, with journals written by hand in four states, which ntfs-3g judged the same, and with the lock of Linux. **To check:** a drive made by a real Windows, one after a real Fast Startup, and BitLocker.

## App folders and the digital clock

- **A folder** is one entry of `appFolders` in the settings: an id, a name and the names of its apps. `Apps.qml` turns it into something that looks like an app, so the taskbar, the start menu and search need to know little about it. On the desktop it is a gadget of the kind `folder-<id>`.
- **Its pictures** are `FolderFace.qml`: up to four apps large, and with more, the last place shows four small ones. `FolderMenu.qml` is the open folder and also where it is named and filled.
- **Its glass** is the clearest there is, `glos-gadget-folder` in `glass.lua`, and follows the style in Settings.
- **The digital clock** is `DigitGlass.qml` in `glos-ui`. `digits.png` tells how far each point is from the edge of a figure, and `digits.frag` makes thick glass of it that bends the wallpaper. Halfway between two such pictures is a shape as well, which is why one figure flows into the next. To change the figures, run `digits.py`.

## PDF and packed files

- **PDF files** open in `Pdf.qml`, a window of `glos-apps`. Poppler reads them (`pdffile.cpp`): pages, search, words to copy, links and locked ones. Firefox stays in the menu, for filling in forms.
- **Packed files** (`.zip`, `.7z`, `.rar`, `.tar` and the like) show what is inside first (`PackSheet.qml`, `pack.cpp`). One file can be looked at without unpacking: it is put in `~/.cache/glos/inside`, for reading only. When everything lies in one folder, that one is open already.
- **Unpacking** is done by `mover.cpp`, next to the packed file and never over something that is there. `bsdtar` takes names as patterns, so signs such as `*` are marked.
- **Not yet:** packed files with a password.

## Scrolling

- **Touchpad and mouse** have a switch each (`glos_hands` in `desktop.lua`). Hyprland turns the wheel around, but does not tell the apps that it did.
- **The touchpad gets faster with the fingers** (`onScroll` in the glass plugin), for all apps at once. Hyprland alone always moves ten points for a millimetre. Here slow fingers move the page five, quick ones fourteen and more, and each further swipe in the same direction within half a second adds to it. `padSpeed` in Settings moves the whole curve.
- **Volume and brightness** share one small bar over the clock and one sound (`VolumePop.qml`). The keys for brightness go through the desktop (`glos:brighter`, `glos:dimmer`), so they also dim a screen without a backlight, and never turn one off. What another program changes is seen in `/sys/class/backlight`.
- **Things that go in steps**, such as the volume or the months, use `Roll.qml`. A touchpad sends dozens of small moves where a wheel sends one, and up is always louder.

## Fingers on the screen

Two fingers belong to what is in the window, three or more to the window itself (the glass plugin counts them, `windows.lua` does the rest): together puts it away or back to its size, apart fills the screen, up shows the open windows, down the desktop, sideways the next desktop. One finger moves a window only by its top row, so scrolling never does. The glass plugin passes the fingers on.

## Laptops that fold back

- **Folded**, the built-in keyboard and touchpad are off, and the power button does nothing (`fold.lua`). Keyboards that are plugged in go on working.
- **The power button** belongs to GlOS while its desktop runs: otherwise systemd would switch the computer off at once. Settings, Battery says what it does. Held down for several seconds it still switches off, which the computer itself does.
- **Pressing and holding.** Some laptops send the press and the letting go at once, so holding cannot be told. GlOS notices (`powerTells`) and Settings says so.
- **Turning.** `glos-tilt` listens to `iio-sensor-proxy`. On some laptops that one stays silent although the sensor works, so `glos-tilt` then reads the sensor itself.
- **Tested** with pretend switches and a pretend sensor. **To check** on a real one: `monitor-sensor --accel`, and which sensors there are in `/sys/bus/iio/devices/*/name`.

## Clicks on the taskbar

- Qt says of every press longer than half a second that a finger made it. The kind of press is therefore read when it starts (`finger`), or a slow click would open the menu instead of the app.
- A small slip of the mouse still counts as a click, and the bar reaches down to the edge of the screen.

## Volumes

- **What a volume is.** A part of the same disk as GlOS, named `GlOS-D` to `GlOS-Z`, with btrfs on it. `@files` is what people see, at `/mnt/D`. `@apps` holds the store apps, if they were moved there. C: is the part GlOS runs from.
- **Who does the work.** `glos-volumes` in glos-system does everything; its first lines list the commands. Files and Settings call it through `glos-admin volumes`, which asks for the password. Moving Steam games needs none.
- **No fstab.** `glos-volumes.service` looks for the volumes at every start and opens them. That is why they are still there after going back to an earlier version.
- **Safety.** Every change names the layout it was meant for (`mark` in the list) and is refused when the disk has changed since. All other parts are compared before and after each write to the table. The last table is kept in `/var/lib/glos/disk-before`, and the log is `/var/log/glos-volumes.log`.
- **Limits.** C: keeps 30 GB, because the installer only replaces a GlOS that large. A volume has at least 5 GB, and can only grow into the free room right behind it.
- **Moving apps.** The store apps move as one set, and the old set goes only when the new one is whole. Steam's folder `steamapps` becomes a link to the volume. Neither may stop when its window closes.
- **To check:** cut the power during a shrink and during a move, close the window halfway, and compare the Windows parts before and after.

## Battery, screen size

- **The time left** comes from what the battery holds and how fast it empties, evened out so that one busy second does not make hours disappear. Above an hour it is rounded to five minutes. While it charges, the watts that go into it stand next to the charge, where the computer tells them (`Machine.qml`).
- **Stop charging at 80%** is `glos-charge`, and `glos-charge.service` sets it again at every start.
- **Saver, Balanced, Fast** are the modes of power-profiles-daemon, which gives the processor hints. In Saver, `glos-power` also holds every core at 60% of its best speed, the screen is dimmed by a third and the glass is the lighter one. The battery on the taskbar is yellow in Saver and violet in Fast. A Dell only keeps to the numbers in the charging mode "Custom" (`charge_types`), so GlOS chooses that and puts the old mode back at 100%.
- **Resolution** offers what the screen lists. Unless somebody answers "Keep" within 15 seconds, the old one comes back (`SetDisplay.qml`).

## How other apps match

- **Frame.** An app that leaves its frame to the desktop gets the glass strip with our buttons. When it fills the screen, the strip lies above the screen's edge, and comes down when the pointer rests at the top or a finger pulls there (`glos.top` in `windows.lua`, `lookHigh` in `glos.patch`).
- **Apps with a top row of their own** (Firefox, GNOME apps) have our buttons in that row instead, and no strip. Firefox takes them from `firefox.css` and `firefox-glos.cfg`. GNOME apps take them from `gtk-glass.css` or `gtk-lights.css`, which `glos-looks` copies to `~/.config/gtk-4.0/gtk.css`, unless somebody has made a file of their own there. Apps from Flathub cannot see that file and show GNOME's own buttons.
- **Questions inside GNOME apps** are glass: `gtk-ask.css`, which both button files bring in. GTK blurs the page behind them itself, so this needs GTK 4.24 or newer.
- **Shadows.** GNOME apps also draw a shadow, which would push their contents aside; they are told that they are maximised, so they leave it out (`checkOwn` in `glos.patch`).
- **Colours, letters and icons.** `glos-looks` runs at the start and whenever day, night or the text size changes. It covers GNOME apps, Firefox and Qt apps. `44-glos.conf` picks Inter and JetBrains Mono. The icon theme GlOS has our folders and files, and Adwaita for the rest.
- **Choosing files.** Apps ask the desktop for this, and `glos.portal` sends them to Files.
- **A window asks for attention** when an app that is open already is handed a file. Hyprland leaves it behind the others, so `window.urgent` in `windows.lua` brings it to the front, but only right after somebody opened something in GlOS (`glos_opening`).
- **Pictures of films and PDF files** are drawn by a program that can see that one file and nothing else (`still.cpp`).
- **Holidays** come from lists that are installed with KDE's calendar parts. Nothing is fetched.

## Getting apps, and games

- **App store.** The button opens Bazaar, which shows Flathub. `glos-shell.install` takes up Flathub's address. Installing from Flathub needs no password for the owner; a package file from elsewhere does. Settings, Apps removes such apps too.
- **`glos-store` starts Bazaar**, not the button itself. It hides what GlOS already has from elsewhere, such as Steam. Bazaar takes that list as plain text, one app on a line (`--extra-blocklist`).
- **The first list of apps** is about 100 MB. `glos-store ready` fetches it a little after the first sign-in, so that nobody meets an endless "Refreshing". Not on a phone's internet, and not in the installer.
- **How large apps are.** `glos-sizes` counts for Settings, Apps what an app fetched later, its games, data and cache. The package list knows only what came in the package: 20 MB for Steam.
- **Steam's first start.** The first time it downloads about 1 GB (3 GB on the disk) and shows nothing at first, so GlOS says so. Steam and its 32-bit parts are in Arch's `multilib` list, which `build.sh` turns on.
- **Sharp games.** Programs made for the older X system, which are Steam and most games, get the real dots of the screen (`force_zero_scaling` in `desktop.lua`). `glos-looks` tells them how large their letters should be, as `Xft.dpi`. Steam no longer listens to `STEAM_FORCE_DESKTOPUI_SCALING`.
- **Borderless games.** One that opens a plain window as large as the screen gets real full screen (`fit` in `windows.lua`).
- **Shortcuts.** `glos-link` opens `.desktop` files from the desktop and from Files. One that is not marked as runnable, such as a downloaded one, asks first and shows what it would run.
- **Graphics driver.** Steam needs a Vulkan driver. The test bench uses the slow one that draws with the processor (`vulkan-swrast`). On a real computer `glos-drivers` chooses.

## Rust

Rust is part of GlOS: `glos-system` needs Arch's `rust`, and `make` and `pkgconf`, which many crates call for. It brings gcc and LLVM along, about 200 MB to fetch and 900 MB on the disk. Somebody who would rather have rustup can install that, as it counts as `rust` too. `glos-cargo.sh` lets programs from `cargo install` be found. The nightly test builds a small program with it.

## Windows apps

Opening an `.exe` or `.msi` starts `glos-windows`, a small window of `glos-apps`. It reads the name, the maker, the picture and whether it is an installer from the file, without running it, and asks once. Then `/usr/lib/glos/glos-windows` does the rest: Wine runs the program, and what the installer puts into Windows' own start menu comes into ours. Settings, Apps uninstalls it.

- **Each app has a place of its own**, `~/.local/share/glos/windows/NAME`. Its "Windows" is a copy of `.fresh`, which is made once (about a minute) and again when Wine or `glos-windows/version` changes. A copy takes hardly any room, because the disk shares what is the same.
- **A box around it** (bubblewrap). The app sees its own place, Documents, Downloads, Music, Pictures, Videos, the desktop, and the folder its file is in. Not the rest of the home folder, not other apps' places, not the keyring or the session's other programs. It does have the network, the sound and the graphics card. This is no protection against viruses: what it can reach, it can spoil.
- **Nothing from the inside is trusted.** The box can say two things: "open this web link" and "this ended". Names and pictures are read from the outside, by us, and a link that leads out of the place is not followed.
- **Wine alone would run every `.exe` outside of the box.** The package turns that off, and hides Wine's own entry.
- **DXVK** draws Direct3D 8 to 11 with Vulkan. Without a graphics card that can do that, Wine's own slower way is used, and in VMware the processor draws. `GLOS_DXVK=yes` or `no` decides it by hand, `GLOS_WINE_TELL=err+all` shows what Wine complains about.
- **The windows go through X** (XWayland). Only then does Wine leave the title bar to GlOS. Their letters follow the scale of the screen each time an app starts.
- **Filling the screen**, a Windows app keeps its title bar, unlike other apps. Windows does not let a window be higher than the screen, and it would leave a black strip (`put` in `windows.lua`).
- **An app that is open already.** Many Windows apps then hand the file over and end at once, without a window of their own. `again` in `glos-windows` knows the app by its place, brings its window to the front and says that all is well.
- **Files** shows the picture inside an `.exe`. It reads only that part, because installers can be huge (`Exe::face`).
- **The folder for a person's own apps** (`~/.local/share/applications`) has to be there before the desktop starts, or it does not notice new apps in it. `glos-session` makes it.
- **Installing over an app that is open** first offers to close it.
- **The robot does not try Windows apps.** It only looks whether Wine and the rest fit together. After a new Wine, install one by hand.
- **WebView2** is Microsoft's part that shows web pages inside apps. `glos-windows` looks for its number in the files of an app, and the window asks before it is fetched (about 300 MB) from Microsoft. Microsoft's own installer would work, but leaves an updater running for ever. So `glos-webview` takes the files out of it without running anything. One copy in `windows/.web` serves all apps, is replaced every two weeks or later when an app is started, and goes with the last app that used it. Two things make it draw: Wine tells it that this is Windows 7, and the processor draws (`--disable-gpu`).
- `glos-windows/known` lists programs that GlOS has itself, that are better from the App store, or that cannot work.
- What cannot run: games with strict anti-cheat, programs that bring a driver, and today's Microsoft 365 and Adobe apps. Tried so far: 7-Zip (`.exe` and `.msi`), Notepad++, and small test programs (.NET, Direct3D 11, web links). No games.

## The version

GlOS carries the year, and this is 27. The number is only in `packages/glos-system/os-release`: change it there (two names and two numbers) and raise `pkgver`. Settings, `glos info`, the image and the releases take it from there. A hook (`94-glos-name.hook`) links `/etc/os-release` to it, because Arch's package puts its own name back. Updates of Arch and Hyprland count on as days, whatever the version.

## Updates

Every night a robot takes the newest Arch, builds the glass for it and starts GlOS in a pretend computer. Only when the desktop, all six apps, Firefox, the sign-in screen and signing in work does it sign that day. Computers with GlOS then offer exactly what was tried.

| File | What it does |
|---|---|
| `robot/night.sh` | One night, from start to the finished folder `out` |
| `robot/desk/try.sh` | The pretend computer and its test |
| `robot/secure.py` | Which packages of tonight close a security hole, and how bad it was |
| `robot/keys.sh` | Makes the keys and says which robots may sign |
| `robot/fix.sh` | Puts your own changes into `ours`, signed by you |
| `packages/glos-system/glos-days` | The part on every computer: looks, checks, installs |
| `../.github/workflows/night.yml` | Runs the night on GitHub and publishes it |

- **When a new Hyprland does not work**, the robot tries again with the last good one. Everything else still goes out, and it opens an issue that says what happened.
- **Two keys.** Yours says which robots may sign and signs GlOS's own packages. It stays in the test machine (`~/.glos-update-key`). Never put it in the project, on GitHub or in a message. The robot has a key of its own; if that is ever stolen, `keys.sh allow` with the next number and a new robot shuts the old one out.
- **What a computer refuses:** a wrong signature, a robot that is not allowed, a changed list or package, an older list of robots. It gets everything first and changes nothing until all of it has been checked.
- **Security.** `secure.py` asks Debian, Alpine, Arch, Mozilla and CISA what was repaired in which version, and the public record of each hole how bad it is. The day then says `fix critical zlib 1:1.4`: whoever has an older one has the hole. Critical means used in attacks already, or called so by those who make the program. When a list does not answer, the day goes out all the same and the report says so.
- **On a computer** `glos-days guard` looks for security updates at every start and then once a day (`glos-guard.timer` comes by every half hour, as a laptop that slept has not counted). It installs a critical one right away, and any other security update when the computer has had no update for a week. Always the whole day, because only that was tried. Not with less than 40% battery, on a phone's internet, while an earlier version is tried, or when somebody just went back from that day. It never restarts the computer. Settings, Updates turns it off (`/etc/glos/alone`).
- **The desktop** looks for everything at every start and then once a week while the computer stays on (`Keeper.qml`).
- **How far an update is** stands in `/run/glos/far`, written by `glos-days`: a number up to 100, then `end` and how it went. Settings reads it, also when it was closed meanwhile.
- **Without an address** in `packages/glos-system/updates`, GlOS says "No updates yet".

### Your own change goes out

1. Raise `pkgver` or `pkgrel` in the package.
2. In the test machine: `packages/build.sh --here`, then `robot/fix.sh ~/.glos-update-key`.
3. Bring `ours` back into the project and push it. The robot starts by itself.

### Going online, once

1. Make a public repository on GitHub with this project in it.
2. In the test machine: `robot/keys.sh robot ~/robot`, then `robot/keys.sh allow ~/.glos-update-key 2 ~/robot`. Use a higher number each time after that. (1 allowed nobody.)
3. On GitHub, under Settings, Secrets and variables, Actions: a secret `GLOS_ROBOT` with what is in `~/robot/secret.asc`. Under Actions, General: read and write permissions.
4. In `packages/glos-system/updates`: `place=https://github.com/WHO/WHAT/releases/latest/download`. Raise the version, build, `fix.sh`, push.
5. Start the job "Night" by hand and look at its report. Then make the image from that day.

A GlOS that is installed already gets the address with `sudo /usr/lib/glos/glos-days from https://github.com/WHO/WHAT/releases/latest/download`.

`packages/build.sh --here` builds without updating Arch first. It first checks that no app uses a name the shared window (`glos-ui/AppWindow.qml`) has too: such an app would quietly replace that part, as Calculator once did with its window buttons.

## Going back to an earlier version

`glos-copies` does all of it: `take` before pacman changes something, `back` from Settings, Updates. The hooks in `glos-system` call it.

- **Where things are.** The system is in `@`, the copies in `@snapshots`. Your files (`@home`), store apps (`@apps`), logs and downloads are apart, so going back leaves them alone.
- **Kernels** lie on `/boot`, outside the copies. Each version is kept there once, under `/boot/glos`.
- **People, passwords and networks** are carried over from the newest version (`people`), or an old password would work again.
- **The menu** shows when `/var/lib/glos/show` or `starting` was there at the last change. `starting` is taken away once a desktop has been up for eight seconds.
- **While trying one** nothing can be installed. Keep it in Settings, or restart for the newest.

## Signing in, locking and sleep

- **One screen for both.** `Welcome.qml` draws it, `greeter.qml` signs in through greetd, `Lock.qml` locks. The glass is `LensGlass.qml` in `glos-ui`, since only the wallpaper is ever behind it.
- **The sign-in screen cannot open anybody's files.** The desktop puts a copy of the wallpaper, picture and glass style in `/var/lib/glos/people` (`glos-people`).
- **The lock survives a crash.** Hyprland keeps the screen covered, and the desktop starts again locked.
- **Sleep waits for the lock**, three seconds at most (`Nap.qml`). The virtual machine never rests by itself unless you choose a time in Settings, Battery.
- **Passwords** go through `/etc/pam.d/glos-sign-in`, `glos-lock` and `polkit-1` (`pam-admin`, for questions from the desktop). `nodelay` is on both `pam_faillock` and `pam_unix`: each of them would hold back a wrong answer for two seconds. Eight wrong ones still lock for a minute.
- **Without Enter.** GlOS notes how long a password is, never the password (`glos-people`, `Quick.qml`): at the installation, when it is changed in Settings, and whenever it was right. The desktop and the sign-in screen each keep a note that the other can read, and the newest one counts. When as much is typed, it is tried. A wrong one is refused right away and changes nothing. Somebody who reads that note knows the length, so only its owner and the sign-in screen can, and Settings, Accounts turns it off.
- **The eye** in every field for a password is part of `Field.qml`.
- **Fingerprints** are called 1, 2, 3. fprintd wants the name of a finger, so they take its names in a fixed order (`Fingers.qml`).
- **This computer only.** `/etc/glos/screen.lua` sets the screens, `/etc/glos/own.lua` adds anything else.

## Who may do what

- **Everything that changes the computer** goes through `glos-admin`, which asks for the password and knows only a fixed list of things. Without a password: installing apps from Flathub, opening drives (not the part a computer starts from, `50-glos-drives.rules`), and the time zone.
- **From the network** nobody gets in (`glos-wall`). There is no SSH server on, and root has no password. `90-glos-safe.conf` keeps others from sending the traffic another way.
- **Only the test bench** has SSH, a person without a password and `sudo` without asking. To see that none of it gets into an image, look into `/var/tmp/glos-iso/system` after making one: `etc/shadow`, `etc/sudoers.d`, `etc/systemd/system`, and no `glos-testbench` in `var/lib/pacman/local`.
- **Whoever can change the repository** can change what the robot signs. So the account on GitHub needs two-step sign-in. The robot's tools are named by their exact content in `night.yml`; change that line on purpose when they get a new version.

## Virus scanner

`glos-virus` looks with ClamAV. Its first lines list what it can do. Nothing of it stays in memory: it needs about 1 GB and 7 seconds for the lists each time, and more for an installer, which it unpacks first.

- **When:** something new in Downloads, a USB stick, a Windows app before it opens for the first time, and whatever somebody asks for in Files or Settings. `Virus.qml` in the shell decides that and says what came of it.
- **What is found is put away**, not deleted: to `~/.local/share/glos/virus`, where nothing can open it. Settings, Privacy gives it back or deletes it.
- **The scanner reads what strangers made**, so it runs in a box: it can read but not write, and has no network.
- **The lists** come from ClamAV once a day (`glos-virus-lists.timer`), about 110 MB the first time. Without them it says "Not checked".
- **Downloads** is watched with a `FolderListModel`. That tells of new files while it is still loading, so only its status is listened to.
- **To try it** use the EICAR test file, which every scanner knows and which does nothing.

## The disk lock

`glos-lock` does everything with the lock (LUKS2); the installer, Settings and Files only ask it. Its first lines say what each word does.

- **What it protects:** a computer that is lost, stolen or sold, while it is off. **What it does not:** a computer somebody tampered with and gave back, because the kernel on an installed GlOS is not checked at the start. Nor one that is on or asleep.
- **One password.** It opens the disk and signs in. Settings changes both. `passwd` in Terminal changes only the sign-in.
- **The recovery key** is shown once, and Settings, Privacy makes a new one.
- **Other volumes** have a key of the system and, from the next start on, the password. One that was made and never restarted has only the key of the system: if GlOS is lost before that, so is the volume.
- **The question at the start** uses the keyboard chosen in the installer. The keyboard on the screen is not there yet.

## Files, copies and the network

| File | What it does |
|---|---|
| `glos-shell/glos-backup` | Copies a home folder to a drive. Drives without Linux rights (exFAT, NTFS) work too. The copies are plain files: whoever has the drive can read them |
| `glos-system/glos-wall` | The firewall (nftables). `/etc/glos/wall` says what is open. Who was turned away is in the journal, and `Knocks.qml` asks about it |
| `glos-apps/glos-net` | Finds computers (as Windows does, and by Avahi) and opens their folders through gvfs. Passwords are kept until you sign out |
| `glos-shell/glos-phone` | Talks to KDE Connect. The ports 1714 to 1764 are open only while the switch in Settings is on |
| `glos-shell/glos-get` | Gets the apps of `Shop.qml` from Flathub |
| `glos-shell/glos-firmware` | Asks fwupd. It is allowed to start with Secure Boot because `glos-start` signs its program |
| `glos-shell/help.json` | The questions of Help |

- **HDR** is offered only when the screen says it knows HDR10. Not tried on a real one.
- **A new time zone.** A clock in the desktop remembers the zone it was made in. `When.moved` starts all of them again.

## Things that look odd but are needed

- **"Failed to find module 'vmd?'"** (also `nvme?` and `ahci?`) in the log at start is harmless. The question mark is for mkinitcpio only. The drivers are there and load by themselves, in both kernels.

- **The desktop has a guard.** `glos-desktop` starts it again when it stops by accident.
- **Pictures of windows that just closed.** Hyprland 0.57 gives no answer when an app asks for one, and then throws the app out: the whole taskbar and wallpaper went with it. `answerPictures` in our glass plugin answers instead. Can go once Hyprland does.
- **Typing in the start menu.** Hyprland cannot give the keyboard from one menu to another without losing letters. So the start menu keeps the keyboard, one dot large, and search shows what it has (`Desk.line`).
- **Sums in search** come from `glos-sums`, the same code as Calculator.
- **A minimised window stays a dot for a moment.** Hyprland fades a window out where it was after we have hidden it, so it flashed back at full size. `store` in `windows.lua` waits until that is over.
- **A finger or a password at the sign-in screen.** greetd asks one question at a time and cannot take it back. A wait for a finger inside PAM would hold up everybody who types. So `glos-finger feel` does the waiting, and stops as soon as the screen puts down a file that says so. The mark `\u0001finger…` in place of a password starts that wait.
- **Fingers on windows.** Hyprland moves and resizes windows with the mouse only. The glass plugin does it for fingers, and tells the desktop when a window was tapped (`glos>>tap`), so the keyboard on the screen comes back.
- **No password.** `glos-people open` notes it for the sign-in screen, which then shows only the arrow. If the empty try is refused, the password field comes back.
- **The keyboard on the screen grows with the screen** where there is a touchscreen (`grow` and `wide` in `Fold.qml`), up to two fifths of the height.
- **Turning while locked.** Hyprland does not tell the lock screen its new size. The glass plugin does.
- **The keyboard on the screen stays until the finger leaves it.** If its window went away under a finger, Qt would take the next touch for the same finger and lose it.
- **Updates while the desktop runs.** It does not watch its own files, or an update would show an error box. A new version starts at the next sign-in.

## Sounds

Everything in GlOS plays its sounds with `glos-sound NAME`, except the keyboard on the screen: its clicks would come too late, so `KeysClick.qml` keeps them ready while it shows. `glos-sound` is the only other place that looks at the switches in Settings, Sound (`sounds` and `soundsOff`). The files are `sound-*.wav` in `packages/glos-shell`, written by `sounds.py` there.

- **When:** signing in and leaving, messages, important messages, reminders, low battery, charger and USB sticks, volume and brightness, a question for the password, a wrong one, and emptying the trash. Clicks, windows and menus are silent, and so is what a person just did, such as a picture of the screen.
- **Messages** stay silent with Do not disturb, when one only replaces an older one, and when the app asks for no sound. Several at once ring once. Nothing rings over the welcome.
- **The welcome** plays once for each time somebody signs in (`GLOS_FRESH` from `glos-desktop`). It waits for the speakers: `pw-play` gives up when there are none yet, as right after starting the computer.
- **Leaving** takes two seconds longer, or the sound would be cut off. Without speakers, with them muted or with the sound off it goes at once.

## Settings

Every choice is kept in `~/.config/glos/settings.json`. The desktop and all windows follow it at once. To change one from a script, use `glos-set`, for example `glos-set glass blue night true`. On its own it shows all settings.

| Setting | What it takes |
|---|---|
| `glass` | `clear`, `blue` or `black` |
| `night` | `true` or `false` |
| `buttons` | `glass` or `lights` |
| `barHides` | `true` hides the taskbar until the pointer touches the bottom edge |
| `tile` | `true` lets the windows share the screen |
| `glassWhere` | `edges`, `some` (the usual) or `all` |
| `glassEase` | `false` keeps the full glass even when the computer is busy |
| `glassLight` | `false` keeps the full glass on battery |
| `barCharge` | `false` leaves the number out of the battery in the taskbar |
| `deskTrash` | `false` hides the Trash on the desktop |
| `appFolders`, `gadgetList` | The app folders, and what lies on the desktop |
| `turn` | `auto` turns the picture with the computer; `0` to `3` keeps it, in quarters |
| `screenKeys` | When the keyboard on the screen comes: `folded`, `always` or `never` |
| `keyboard`, `keyboard2` | The keyboard, and a second one to change to. Empty for none |
| `clock12` | `true` writes 2:05 PM |
| `dateFormat` | The date on the taskbar: `dd/MM/yyyy`, `MM/dd/yyyy`, or nothing for Fri 1 Jan |
| `naturalScroll`, `padScroll` | The page follows the wheel (usually not), and the fingers on a touchpad (usually) |
| `tapDrag` | `true` lets a tap and a touch right after it hold the button of the touchpad |
| `padSpeed` | How far the touchpad scrolls, 0 to 100 |
| `openView` | How Windows + Tab shows the windows: `flip`, or `flat` for side by side |
| `wifiRoam` | `false` stays on a weak Wi-Fi although a known one is much stronger |
| `virus` | `false` stops looking at downloads, USB sticks and Windows apps |
| `quickSignIn` | `false` waits for Enter after a password |
| `powerKey`, `powerHold` | What the power button does when it is pressed, and when it is held: `sleep`, `dark`, `off` or `none` |
| `powerTells` | `false` once the computer turned out not to say how long its power button is held |
| `colours` | A filter over the screen: `turned`, `grey`, `red`, `green`, `blue`, or empty |
| `pointerSize`, `stickyKeys`, `flashes`, `lessMotion` | Easier to see, press, notice and bear |
| `phone` | `true` runs the phone link |
| `hdr` | The screens that show HDR |

The rest are changed in the Settings app. Calendar events are in `~/.local/share/glos/calendar.ics`.

## Shortcuts

| Press | What happens |
|---|---|
| Windows key | Opens or closes the start menu |
| Right click on the desktop | Adds gadgets and app folders, changes the wallpaper |
| Ctrl + Space | Search |
| Windows key + arrow | Left or right half, then up or down for a quarter. Up fills the screen, down goes back or minimises |
| Windows key + Tab, or Ctrl + Shift + Space | Open windows, side by side or as Flip 3D |
| Alt + Tab | The next window |
| Alt + F4 | Closes the window |
| Windows key + K | Shows all shortcuts on a glass keyboard |
| Print, or Windows key + S | Screenshot of a window, a piece or the whole screen |
| Windows key + L | Locks the screen |
| Windows key + M | Shows the desktop, and brings the windows back |
| Windows key + V | What was copied before |
| Windows key + . | Emoji |
| Windows key + R | Records the screen, and stops again |
| Windows key + Space | The other keyboard language |
| Windows key + number | That desktop. With Shift, the window goes there |
| Windows key + Ctrl + left or right | The desktop beside |
| Windows key + Shift + left or right | The window goes to the other screen |
| Windows key + plus or minus, or the wheel | Magnifier |
| Windows key + U | Accessibility |
| Windows key + A | Reads what is selected aloud |
| Windows key + F1 | Help |
| Ctrl + Shift + Esc | System monitor |
| Windows key + drag | Moves the window. With the right button it resizes |
| Windows key + Enter | Opens a terminal |
| Windows key + Q | Closes the window |

## Only for testing

The virtual machine has no password: press Enter or the arrow to sign in. Windows key + Alt + 1, 2 or 3 (glass) and D or N (day, night) work only there. Click inside it to use the mouse, and press Ctrl+Alt to let the pointer out: VMware's free pointer froze for two seconds whenever a window was dragged to the top (`62-vmware-mouse.rules`). Nothing from `vm` goes into the real GlOS.
