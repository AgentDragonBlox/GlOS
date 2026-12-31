//@ pragma AppId glos-settings
//@ pragma UseQApplication
import Quickshell

// The Settings app. It lives next to the desktop because both work from the same parts.
ShellRoot {
    settings.watchFiles: false // an update replaces these files while they are in use
    SetWindow {}
}
