# windows-deck

A Stream Deck style touch panel for Windows. It fills a monitor (meant for a small touch
monitor in front of the mouse) with large buttons and presses them on
[windows-link](https://git.sis.jp/miyabisun/windows-link), the resident server that does
the actual work: switching the audio output, toggling an application's volume and so on.
The panel is drawn with [GPUI](https://www.gpui.rs/), the UI framework of the Zed editor.
It runs as one process, without a browser engine.

The panel holds no button definitions of its own. It shows the buttons windows-link has,
in their order, with their current state, and follows changes through windows-link's
`/events` socket. Tap, click, or use Tab and Enter.

- A failed press shows why on that button (for example, the device to switch to is not
  connected) until the button is pressed again.
- While windows-link cannot be reached, a notice says so, the buttons cannot be pressed,
  and the panel reconnects by itself.
- The theme follows the Windows light/dark setting.

## Virtual desktops

The panel stays on every Windows virtual desktop: once connected (and again after every
reconnection) it asks windows-link to pin its window. A row of tabs at the top shows the
desktops, with the current one selected. Switching desktops in Windows moves the
selection; tapping a tab switches Windows to that desktop. Renamed, added and removed
desktops show up right away.

Each tab shows windows-link's shared buttons (except those that list the desktop in
`except`) followed by the buttons of the desktop's own file, `desktops/<desktop name>.yaml`
in windows-link's configuration folder. If windows-link cannot reach the virtual desktops,
there are no tabs and every button is shown.

At the right end of the tab row:

- **+** lists the desktop files that have no desktop (for example after the desktop was
  renamed or removed in Windows); picking one creates that desktop and switches to it.
- **Moon** rests the PC right away instead of putting it to sleep: windows-link darkens every
  monitor but the panel's (brightness 0 over DDC/CI and a black window over each), and the
  panel turns dim and grey with a single wake button. Waking puts each monitor's brightness
  back; a monitor whose brightness windows-link could not put back, after trying again
  itself, does not keep the panel resting: the tab bar says which it is. Nothing is unplugged, so none of the USB devices chime as they do after sleep. The
  panel's monitor is the one set as `monitor` in its configuration; see windows-link's
  "Resting" section.

Buttons with an icon in windows-link (an exe's or a shortcut's Windows icon, or a picture on
the web such as DLsite's favicon) show it next to their label. Other buttons show an icon of
their state: the current output device when windows-link says which is a speaker and
which headphones (`device_icons`), whether sound is muted, and a speaker for the mixer.

## Mute and mixer

- A **mute** button (`audio.mute_toggle`) mutes the Windows output, or unmutes it, and shows
  which with its icon (a speaker with sound, or crossed out in red).
- An **application mute** button (`audio.app_mute_toggle`, needs windows-link 0.1.23 or
  later) mutes one application, or unmutes it, keeping its volume: the same mute as that
  application's speaker in the mixer.
- A **mixer** button (`audio.mixer`) shows the volume and opens the mixer: the whole volume
  on top, then each application that has sound; tap where a slider should be, or slide it.
  The speaker at the left of a row mutes the output or that application alone, as in
  Windows' volume mixer. Moving a volume unmutes it.

## Game library

A windows-link `steam.library` button opens your Steam library in a dialog covering 80% of
the screen:

- Type in the search field at the top to narrow the games by name, like fzf: games that
  contain every word come first, then those where each word's letters appear in order
  (full-width and half-width letters and case do not matter).
- The chips below it are your labels (Steam's favorites and hidden, and your own
  collections); tap them to narrow the list (a game in any selected label shows). The
  first chip, **ラベル非登録**, stands for games without any label and is selected when the
  dialog opens, so the games still to sort come first; it is never selected with another
  label (tapping a label takes it off, tapping it takes the others off). Games in
  a label the button hides (`hide` in windows-link, for example `非表示`) show only while
  that chip is selected.
- **+** at the end of the chips makes a label. Long-press a chip to rename or delete it
  (deleting asks first and keeps the games; Steam's own labels cannot be renamed or
  deleted).
- Drag a game onto a label chip with the mouse to put it in that label (a finger's long
  press keeps opening the menu).
- Tap a game to start it (or bring it to the front when it runs; a game that is not
  installed opens Steam's install dialog). The dialog stays open where it was, saying
  the game started, so you can go on sorting from there.
- Long-press (or right-click) a game for its menu: **TOPに固定** pins it to the tab, where pinned games
  follow the tab's buttons as tiles with the game's picture; **ローカルファイル閲覧** opens
  its install folder; **ラベル設定** lists the labels with a check for each, to put the game
  in or take it out, and makes a new one. A pinned tile starts its game when tapped, and
  its long-press menu has **TOPから外す**.

Changing labels needs windows-link to reach the Steam client (see windows-link's README,
"Labels"); until then the panel says why and leaves the label controls off.

Esc, tapping outside the dialog, or its close button closes it. When windows-link cannot
list the games you own (for example without a Steam Web API key) the dialog lists the
installed ones and says why. Enter in the search field starts the first game found.

A `dlsite.library` button opens the DLsite games in DLsiteNest's folders the same way.
Their pictures are the works' DLsite art (or, for games windows-link has not matched to a
work, their program icons), and the maker shows under the title and can be
searched. A game with several programs asks once which one starts it
(the choice is remembered); its menu has **起動ファイルを選ぶ** to change it. Its labels are
kept by windows-link, so they work without Steam.

The list comes as windows-link orders it: the games played last first, then those
installed last. The button next to the search field puts it in order of DLsite's update
date or of the purchase date instead, newest first (an order shows only when windows-link
knows that date for some game; games without it follow). While it is so, each game's note
starts with that date, and the order stays for that library until the panel restarts. A
game's menu (on its tile in the list or on TOP) has **販売ページを開く**, which opens its DLsite
page in the default browser.

A `dlsite.library` button that windows-link sets up for the DLsite works that are not games
(voice, video, CG, manga; one button for the all-ages works, one for the R18 ones) opens the
same dialog. Tapping a work opens it in the default browser (DLsite Play); a video is
downloaded by windows-link instead (needs windows-link 0.1.58 or later), and tapping it
opens its folder in Explorer. A video not here yet says how its download goes under its
title, as a game does. The dialog says the work opened, its menu has no
**ローカルファイル閲覧**, and the list's own order is the works opened last.

A `fanza.library` button opens the FANZA games bought the same way. While windows-link has no
FANZA sign-in, the button says **ログインが必要です** and the list offers **ログイン**: it opens a
login window of the panel's own on the primary monitor (shown on every virtual desktop),
where you sign in to DMM yourself. Once the window reaches FANZA's library it closes and
hands DMM's cookies to windows-link (needs windows-link 0.1.21 or later), which then lists
and downloads the games. The login window is a WebView2 browser in a process of its own.
That process starts for the sign-in and ends when its window closes. DLsite signs in the same way (needs windows-link 0.1.42 or later):
its window opens DLsite Play, where you pass DLsite's check and sign in yourself, and
closes once DLsite Play shows, handing DLsite's cookies to windows-link.

Long-press (or right-click) a library button for **ライブラリを更新** (needs windows-link
0.1.22 or later). For Steam it starts the updates of the games outside the hidden labels
and opens Steam's install screen for those not installed, where you confirm the folder and
any EULA; what started shows at the bottom of the screen for a few seconds. For DLsite and
FANZA it starts windows-link's downloads of the games bought and not there yet, and of
DLsite's updates, now instead of at the next 6-hourly round, and opens **更新の状況**, which
the same menu also has: what the round is doing (reading the purchases, or how many of
its downloads and updates are done) or when the last one ended, why the purchases or the
games' folder could not be read, and each game with how it goes. It follows the round while open, and
**今すぐ更新** starts another once it has ended. When nothing could start, the button says
why.

## Requirements

- Windows 10 or 11 (x64); signing in to FANZA or DLsite also needs the WebView2 runtime
  (included in Windows 11)
- windows-link 0.1.3 or later running on the same PC (it allows this panel's window to
  read its API); the Steam library needs 0.1.6 or later, the DLsite library 0.1.9 or later (0.1.10 for its art,
  0.1.41 for its orders by date, its shop pages and **更新の状況**, 0.1.57 for its works that are
  not games)
- To build: Rust 1.96 (selected by `rust-toolchain.toml`) with the MSVC toolchain

## Install

Download `windows-deck-x86_64-pc-windows-msvc.exe` from the
[latest release](https://git.sis.jp/miyabisun/windows-deck/releases/latest) and save it as
`%LOCALAPPDATA%\Programs\windows-deck\windows-deck.exe`, then register it to
[start at logon](#start-at-logon). From PowerShell:

```powershell
$dir = "$env:LOCALAPPDATA\Programs\windows-deck"
New-Item -ItemType Directory -Force $dir | Out-Null
Invoke-WebRequest -OutFile "$dir\windows-deck.exe" `
  https://git.sis.jp/miyabisun/windows-deck/releases/download/latest/windows-deck-x86_64-pc-windows-msvc.exe
```

Only a copy in that folder [updates itself](#updates). Each release also has a `.sha256`
file to check the download against. To sign in to FANZA or DLsite on Windows 10, install the
[WebView2 runtime](https://developer.microsoft.com/microsoft-edge/webview2/) (the
"Evergreen Bootstrapper"); Windows 11 already has it.

## Build and run

```powershell
cargo build --release
.\target\release\windows-deck.exe
```

Only one panel runs at a time: starting it again brings the running one to the front.

`windows-deck --version` prints the version. The release build writes its log to
`%LOCALAPPDATA%\windows-deck\windows-deck.log`.

## Configuration

An optional YAML file at `%LOCALAPPDATA%\windows-deck\config.yaml`
(`WINDOWS_DECK_CONFIG` overrides the path):

```yaml
link: http://127.0.0.1:4730 # windows-link URL (default)
monitor: mon-e2fd9cff7a99f8d8 # monitor to fill
```

`monitor` is matched against windows-link's `GET /touch-monitors` by `id`, `name` or
display name (`\\.\DISPLAY2`), ignoring case; the `id` stays the same when display
numbers change. The panel fills only that monitor. Until windows-link answers and
reports the monitor as connected, the panel stays hidden and checks again every few
seconds; it never falls back to another monitor.

Without `monitor` (or when the file cannot be read) the panel opens as an ordinary
window on the primary monitor that lists windows-link's monitors and asks for one.
Write the setting and press **再読み込み**, or restart the panel after editing the file.

## Start at logon

Register a Task Scheduler task that starts the [installed](#install) exe when you sign
in. The trigger is limited to your own logon, so no administrator rights are needed:

```powershell
$dir = "$env:LOCALAPPDATA\Programs\windows-deck"
$action = New-ScheduledTaskAction -Execute "$dir\windows-deck.exe"
$trigger = New-ScheduledTaskTrigger -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME"
$settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) `
  -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
Register-ScheduledTask -TaskName windows-deck -Action $action -Trigger $trigger `
  -Settings $settings -RunLevel Limited -Force
Start-ScheduledTask -TaskName windows-deck    # start it now
```

The panel has no title bar; close it with Alt+F4 or `Stop-Process -Name windows-deck`.

## Updates

The installed panel checks the latest Forgejo release when it starts and every hour. When
the release is newer than itself it updates without asking, the same way windows-link
does:

1. downloads the exe and its `.sha256` file over HTTPS from `releases/download/<tag>/`
   and checks the SHA-256,
2. saves it as `windows-deck.exe.new` and checks that it runs and reports the release's
   version,
3. renames the running exe to `windows-deck.exe.old` (Windows allows renaming a running
   exe, not replacing it) and moves the new one into its place,
4. starts the new exe and exits. The new panel waits for the old one to close, and
   deletes `windows-deck.exe.old` once its window is shown.

There is no signing key: the download is trusted through Forgejo (`git.sis.jp`), HTTPS and
the SHA-256 published with the release, so a fork can publish its own releases the same way.
When no release is published yet (`/releases/latest` returns HTTP 404), the check completes
quietly without logging an error. Any other failure leaves the running version as it is and
is logged; the next check tries again. Debug builds and copies run from anywhere other than
`%LOCALAPPDATA%\Programs\windows-deck` never update. Nothing needs administrator rights.

To check right away instead of waiting for the hour, run
`%LOCALAPPDATA%\Programs\windows-deck\windows-deck.exe --check-update` while the panel is
running; the running panel does the check (see the log for the result).
The latest release's tag is read from where
`https://git.sis.jp/miyabisun/windows-deck/releases/latest` redirects to, without calling
an authenticated API.
`WINDOWS_DECK_UPDATE_URL` points the panel at another repository laid out the same way
(`/releases/latest` redirecting to `/releases/tag/vX.Y.Z`, the files under
`/releases/download/vX.Y.Z/`; plain HTTP only for `127.0.0.1`, `localhost` and `[::1]`, for
testing).

Releases are bumped, published to Forgejo Releases and deployed locally with the PowerShell
scripts under `tools/release/`:

- `tools/release/bump-patch.ps1`: bumps the patch version in `Cargo.toml` / `Cargo.lock` and
  creates the `release: vX.Y.Z` commit and `vX.Y.Z` tag.
- `tools/release/publish-release.ps1`: runs `cargo build --release --locked`, generates the
  release exe and `.sha256` file, and publishes them idempotently to Forgejo Releases
  (`https://git.sis.jp/miyabisun/windows-deck/releases`).
- `tools/release/deploy-local.ps1`: safely replaces
  `%LOCALAPPDATA%\Programs\windows-deck\windows-deck.exe` and restarts the resident panel.

## Development

```powershell
git config core.hooksPath .githooks  # once per clone: the gate below
cargo fmt --check
cargo clippy --all-targets --locked -- -D warnings
cargo test --locked
```

These are every check: formatting, Clippy and the tests. The tests also drive the panel's
screens in GPUI's test context. A stand-in for windows-link (`src/link/mock.rs`) answers
them, so they need no windows-link, Steam or audio devices. There is no CI
that tests: the `pre-push` hook in `.githooks` runs the checks before `main` or a release
tag is pushed, and refuses the push when anything fails (or when the commit being pushed is
not the clean working tree). Other branches are pushed without it. Releases are built and
published locally with `tools/release/`.

The design rules are in [DESIGN.md](DESIGN.md).

## License

MIT
