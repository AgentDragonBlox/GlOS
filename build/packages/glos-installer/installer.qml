//@ pragma AppId glos-installer
//@ pragma UseQApplication
import Quickshell

// Installs GlOS from a USB stick: a welcome on the wallpaper, one window of glass with the steps, and a goodbye on the wallpaper.
ShellRoot {
    settings.watchFiles: false
    InstallScreen {}
    InstallWindow {}
}
