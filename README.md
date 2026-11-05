# sway-configs-arch

[SwayFX](https://github.com/WillPower3309/swayfx) (or plain sway) for Arch Linux / CachyOS, with a [quickshell](https://quickshell.org) bar, a settings panel, a launcher and wallpaper-driven theming. The shell is ported from [buttersway](https://justaguy.dev/butter/sway) (Debian 13) to Arch.

![the bar, the settings panel and the launcher](screenshot.png)

## What's inside

| Component | Role | Where |
|---|---|---|
| SwayFX / sway | Window manager; SwayFX adds rounded corners and shadows | [config/](config/), [share/defaults.conf](share/defaults.conf) |
| [quickshell](https://quickshell.org) | Bar, settings panel, launcher, command menu, popups, lock screen | [share/quickshell/](share/quickshell/) |
| kitty | Terminal, plus the drop-down scratchpad | [share/kitty/](share/kitty/) |
| dunst | Notifications | [share/dunst/](share/dunst/) |
| rofi | Power menu | [share/rofi/](share/rofi/) |
| awww + butterpal | Wallpaper, plus the palette taken from it | [share/scripts/wallpaper-theme](share/scripts/wallpaper-theme) |
| Orchis + Colloid | GTK theme and icons, recolored to match the wallpaper | built by [install.sh](install.sh) |

Picking a wallpaper (`Super + Shift + p`, or the panel's Wallpaper tab) recolors the bar, sway's borders, kitty, rofi, dunst, GTK apps and the icon set.

## Install

```sh
git clone https://github.com/shahinabdi/sway-configs-arch.git
cd sway-configs-arch
./install.sh
```

Then log out (or reboot) and pick **buttersway** at the login screen.

```
./install.sh                    packages, themes, the setup's files, login entry
./install.sh --only-config      the setup's files only (alias: --no-pkgs)
./install.sh --update           git pull, then --only-config
./install.sh --layout=qwerty    azerty | qwerty (otherwise: the last pick, else it asks)
```

The installer does the following:

- runs `pacman -Syu` and installs the packages. It keeps the sway you already have. On a fresh machine it installs swayfx from the repos (CachyOS has it) or from the AUR via `paru`/`yay`, and falls back to plain sway.
- builds [butterpal](https://justaguy.dev/drew/butterpal) (v0.3.2) into `/usr/local/bin`.
- builds the Orchis GTK template and the Colloid icon themes into `~/.themes` and `~/.local/share/icons`, at pinned tags.
- moves a sway config that isn't this setup's (such as the old waybar/wofi one from this repo) to `~/.config/sway.bak.<date>`.
- installs the `buttersway` login entry. It leaves an existing display manager alone; if there is none, it offers to install SDDM with the Sugar Candy theme.
- clones the [wallpaper collection](https://github.com/drewgrif/wallpapers) into `~/.config/sway/wallpaper` and adds this repo's `current.jpg`.
- enables the Starship prompt in `~/.bashrc` if it isn't set up yet.

To update later, use **Update setup** in the command menu (`Super + Shift + m`), or `./install.sh --update`.

> **NVIDIA:** untested. `buttersway-session` passes `--unsupported-gpu` when the `nvidia_drm` module is loaded. `nvidia-setup.sh` checks for kernel modesetting.

## Five things to know

1. **`Super + /` shows every keybinding.** The settings panel also has tabs for window rules and scratchpads, layout, gaps and borders, the bar, wallpapers and displays. Most things you would edit a file for can be done there.
2. **Your config is six files in `~/.config/sway/`.**
   - `keybinds.conf` has every binding.
   - `rules.conf` has every window rule and scratchpad.
   - `local.conf` holds your overrides. It is read last, so it wins.
   - `autostart.conf`, `env` and `config` (which includes the others) complete the set.

   The setup's own files live in `~/.local/share/buttersway` and are replaced on update. Generated colors and the bar's settings live in `~/.local/state/buttersway`. An update never overwrites a file you edited: the new version lands beside yours as `FILE.new`.
3. **`Super + Shift + r` reloads** sway. No logout needed.
4. **Twelve workspaces, shared between monitors.** One monitor gets all twelve. Two get 1–6 and 7–12. Three get 1–4, 5–8 and 9–12.
5. **SwayFX extras live in `~/.local/state/buttersway/fx.conf`**, written only when swayfx is installed. To change the corner radius or shadows, put your own values in `local.conf`.

## Keybindings

The repo ships AZERTY (`xkb_layout fr`). With `--layout=qwerty`, the installer writes `1 … 0 - =` for the workspace keys instead. `$mod` is Super.

| Keys | Action |
|---|---|
| `Super + Enter` | Terminal (kitty) |
| `Super + ²` (`` ` `` on QWERTY) | Drop-down terminal |
| `Super + Space` | App launcher |
| `Super + /` | Keybinding help / settings panel |
| `Super + Shift + p` | Wallpaper picker |
| `Super + Shift + m` | Command menu |
| `Super + Shift + t` | Layout settings |
| `Super + Shift + n` | Network app |
| `Super + Ctrl + b` | Hide or show the bar |
| `Super + b` / `Super + Shift + b` | Firefox / private window |
| `Super + f` / `Super + e` | File manager (thunar) / editor (geany) |
| `Super + x` | Power menu |
| `Super + Esc` | Lock screen |
| `Super + q` / `Super + Shift + q` | Close window / quit sway |
| `Super + Shift + Space` | Toggle floating |
| `Super + Shift + f` | Fullscreen |
| `Super + t` / `Super + w` | Cycle split, tabbed, stacking / tabbed |
| `Super + h j k l` or arrows | Focus (`+ Shift` moves, `+ Ctrl` resizes) |
| `Super + & é " ' ( - è _ ç à ) =` | Workspaces 1–12 (`+ Shift` moves the window and follows it) |
| `Super + ,` / `Super + ;` | Focus previous / next monitor (`+ Shift` sends the window) |
| `Super + s` / `Super + Shift + s` | Screenshot: full / region (`Print` works too) |
| `Super + Ctrl + s` / `Super + Alt + s` | Screenshot: region to clipboard / annotate in swappy |
| `Super + scroll`, 3-finger swipe | Previous / next workspace |

## Repository layout

```
├── install.sh            installer / updater
├── buttersway-session    login wrapper: reads ~/.config/sway/env, starts sway
├── buttersway.desktop    the login screen's session entry
├── nvidia-setup.sh       NVIDIA modesetting check
├── config/               your files, copied to ~/.config/sway once
├── share/                the setup's files → ~/.local/share/buttersway
│   ├── defaults.conf     sway defaults (included first)
│   ├── quickshell/       the bar, settings panel and popups
│   ├── quickshell-lock/  the lock screen
│   ├── quickshell-network/  the network app
│   ├── scripts/          wallpaper-theme, keybinds, rules, screenshot, ...
│   └── kitty/ dunst/ rofi/ swappy/
└── state/                the default colors → ~/.local/state/buttersway
```

## Contributing

Issues and pull requests are welcome. Shell scripts are checked with ShellCheck in CI.

## License and credits

[GPL-2.0](LICENSE). The quickshell shell, scripts and sway layout come from [buttersway](https://justaguy.dev/butter/sway) by JustAGuy Linux, which is GPL-2.0. The Arch port, the AZERTY layout and the SwayFX integration are by Shahin ABDI.
