# Troubleshooting

A quick guide to the snags people hit most. If none of it helps, jump to [reporting a useful bug](#reporting-a-useful-bug) at the end.

The permission and uninstall commands below all point at Lattice's bundle identifier, `io.github.sam32j.lattice`.

## The app will not open

Lattice builds are not currently notarized by Apple. For a trusted download, try opening the installed app, then use System Settings > Privacy & Security > Open Anyway. Read the [Lattice first-launch guide](../TROUBLESHOOTING.md) for the full instructions, an app-specific quarantine workaround and warnings you should not bypass. That guide is also included in the DMG.

Vorssaint is the separate upstream project. Signing or notarization statements about its downloads do not establish the status of a Lattice build.

Lattice lives in the menu bar, so once it starts, look for its icon up there rather than in the Dock.

## A feature does nothing, or a permission will not stick

Most features lean on a macOS permission, which the [permissions guide](PERMISSIONS.md) lays out. When something does nothing, walk through this.

1. Open System Settings, Privacy and Security.
2. Find the permission the feature needs and make sure Lattice is listed and switched on.
3. If it is listed and still quiet, toggle it off and back on.

Lattice refreshes permission status while the app is active. If a required permission is revoked, affected features are switched off. After granting it again, return to the feature’s settings and enable it; a restored grant does not automatically reactivate it.

### Accessibility

This one powers the scroll direction inverter, Window Layout, the switcher, Dock Preview, Finder cut and paste and quit on close. If they do nothing, open System Settings, Privacy and Security, Accessibility and confirm Lattice is switched on. If you rebuilt the app yourself, its signature can shift and macOS may treat it as a different app, so remove the old Lattice entry with the minus button and grant it again. For steady local signing while you develop, see the [contributing guide](../CONTRIBUTING.md).

### Screen Recording

This one feeds window titles and thumbnails in the switcher and Dock Preview. If previews fall back to app icons or Dock Preview stays unavailable, switch Lattice on in System Settings, Privacy and Security, Screen Recording. macOS may ask you to quit and reopen the app after you grant it.

### System Audio Recording

This permission is used by the mixer, the optional live equalizer and system audio capture for recordings. If a feature asks for it, open System Settings, Privacy and Security, Screen and System Audio Recording, and switch Lattice on. See the [permissions guide](PERMISSIONS.md#system-audio-recording) for what each feature does with the audio.

### Automation

Finder cut and paste and the uninstaller may ask for Automation. If a Finder move does nothing after a denial, open System Settings, Privacy and Security, Automation, and allow Lattice for Finder. Homebrew opens its commands in your default terminal and needs no Automation.

## Clipboard history does not copy or paste

First check whether a fresh copy appears in history. History must be enabled,
and copies from excluded apps or marked as concealed are not saved. Compare
copy-only followed by Command-V with automatic paste. If only automatic paste
fails, check Accessibility and the app that should receive the paste.

A failed history copy sounds the system alert and does not trigger automatic
paste. A request also fails after five seconds, or if another history copy is
still pending. Expired requests that have not started are skipped. A write
already in progress can still change the clipboard; it cannot be rolled back.

If another app stops answering a clipboard read, history waits for that read
to end instead of adding more reads behind it. The deadline does not unblock
macOS. If copying fresh text does not restore history, quit and reopen the
source app and Lattice. Include the source app and macOS version in a report;
do not include private clipboard content.

## Homebrew and your shell startup files

Homebrew inside Lattice uses the proxy and `HOMEBREW_*` settings your shell
exports, so it reaches the same servers as Terminal. To find them, Lattice
starts your login shell once per launch, the way Terminal does, which reads
`~/.zprofile` and `~/.zshrc`. Because Lattice starts it, a startup file that
reads a protected folder asks for access in Lattice's name.

During that run `LATTICE_RESOLVING_ENVIRONMENT` is set to `1`. A startup file
can check it to skip work that only makes sense in a terminal window, such as
starting a multiplexer or a slow prompt:

```sh
[[ -n $LATTICE_RESOLVING_ENVIRONMENT ]] && return
```

## Keeping settings in your dotfiles

At launch, Lattice loads `~/.config/lattice/settings.plist` if the file is new
or its contents changed since it was last loaded. On the first upgrade from
a version that did not record a fingerprint, Lattice applies the file once,
including any changes made since the previous launch.
An absolute `XDG_CONFIG_HOME` selects the parent of `lattice/`. The Developer
build uses `lattice-dev/`. Git, Stow or Home Manager can own the file,
including a symlink to a read-only target. Edits made during a session take
effect the next time you launch the app.

Create a starting file with **Save to settings file…** under Settings >
Data & Permissions, which shows the path and asks before writing, or export
from the command line. Backups include your text snippets, so review the
contents before sharing one.

```sh
/Applications/Lattice.app/Contents/MacOS/Lattice --export-settings ~/.config/lattice/settings.plist
```

Keep the backup version and the `settings` dictionary. You can trim the
dictionary to just the settings you want to manage. Omitted preferences and
snippets stay local, and the app only reads this file during normal use.
An explicit export or save replaces its destination with a complete snapshot,
and the app never writes the file on its own. Settings you change in the app
stay as they are until the file changes; save again to carry them into the
file. A read-only target, such as a
Nix store link, is left unchanged and the save reports that it failed.
Export to a separate path to review changes to a hand-maintained file.
The Import button and `--import-settings FILE` restore the backup. The restored
values stay until the XDG file changes again.
Quit the app before importing from a script.

Apps opened from Finder inherit the login environment. To choose a custom
folder, set it with `launchctl setenv XDG_CONFIG_HOME "$HOME/my-config"` and
reopen Lattice.

## Resetting permissions

To wipe Lattice's granted permissions and let macOS ask again from scratch, pick one of these.

- **From the app.** Settings → Data & Permissions → Clear all permissions resets macOS grants and disables Launch at login. Saved configuration remains, but features that require missing permissions switch off. Restart Lattice when prompted, then grant access and enable the features you want to use.
- **From Terminal.** Reset all of Lattice's privacy permissions at once.

  ```sh
  tccutil reset All io.github.sam32j.lattice
  ```

  Or reset a single kind, for example.

  ```sh
  tccutil reset Accessibility io.github.sam32j.lattice
  tccutil reset ScreenCapture io.github.sam32j.lattice
  ```

  A self-built Developer variant has its own grants under
  `io.github.sam32j.lattice.dev`. Resetting is the way out when System Settings
  shows the permission as granted but the app disagrees — that happens when a
  grant was given to an earlier ad-hoc build whose signature no longer matches.

## Clean uninstall

The bundled script takes out everything Lattice added, the app itself, its preferences and saved state, the login item, its privacy grants, and the optional closed lid `sudoers` rule.

```sh
./Tools/uninstall.sh
```

Run it from a clone of the repository, or download the single script from the repo. Would you rather do it by hand? Quit Lattice, drag it from Applications to the Trash, then clear its permissions.

```sh
tccutil reset All io.github.sam32j.lattice
```

## Reporting a useful bug

A clear report gets fixed faster. Try to include the following.

- **What you did**, what you expected, and what actually happened.
- **Your versions**, both the Lattice version from Settings → About and your macOS version.
- **Steps to reproduce**, as specific as you can make them.
- **A screenshot or short screen recording**, when the issue is something you can see.

If you have a build from source, the self test prints a quick health summary that is handy to paste in.

```sh
./build/Lattice --selftest
```

Open a report from the [new issue](https://github.com/sam32j/lattice/issues/new/choose) page, and see [support](../SUPPORT.md) for every way to get help.
