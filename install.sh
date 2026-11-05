#!/bin/bash

# buttersway for Arch / CachyOS — installer.
#
#   ./install.sh                     packages, themes, the setup's files, login entry
#   ./install.sh --only-config       the setup's files (and packages added to the
#                                    list since, never removing any); what the
#                                    command menu's "Update setup" runs
#   ./install.sh --update            git pull, then --only-config
#   ./install.sh --layout=qwerty     keyboard layout (azerty|qwerty); otherwise the
#                                    last one picked, else asked, else azerty
#
# Your files in ~/.config/sway are never overwritten once you edit them:
# a newer shipped version lands beside yours as FILE.new.

set -e

ONLY_CONFIG=false
UPDATE=false
LAYOUT=""
while [[ $# -gt 0 ]]; do
    case $1 in
        --only-config|--no-pkgs) ONLY_CONFIG=true ;;
        --update) UPDATE=true ;;
        --layout=*) LAYOUT="${1#*=}" ;;
        --help|-h)
            sed -n '3,14p' "$0" | sed 's/^# \{0,1\}//'
            exit 0
            ;;
        *)
            echo "Unknown option: $1 (--help lists them)" >&2
            exit 1
            ;;
    esac
    shift
done
case "$LAYOUT" in
    ""|azerty|qwerty) ;;
    *) echo "invalid --layout '$LAYOUT' (azerty or qwerty)" >&2; exit 1 ;;
esac

# Paths
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/sway"
KEPT_NEW=()
TEMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/buttersway.XXXXXX")"
LOG_FILE="$HOME/buttersway-install.log"

# Logging and cleanup
exec > >(tee -a "$LOG_FILE") 2>&1
trap 'rm -rf "$TEMP_DIR"' EXIT

RED='\033[0;31m'
YELLOW='\033[1;33m'
GREEN='\033[0;32m'
CYAN='\033[0;36m'
NC='\033[0m'

die() { echo -e "${RED}ERROR: $*${NC}" >&2; exit 1; }
warn() { echo -e "${YELLOW}WARNING: $*${NC}" >&2; }
msg() { echo -e "${CYAN}$*${NC}"; }

[ "$EUID" -ne 0 ] || die "Run this as your user, not root: it uses sudo where it needs to"
command -v pacman >/dev/null 2>&1 || die "pacman not found: this installer is for Arch Linux and its derivatives (CachyOS, EndeavourOS, ...)"

if [ "$UPDATE" = true ]; then
    if git -C "$SCRIPT_DIR" rev-parse --git-dir >/dev/null 2>&1; then
        msg "Pulling the latest changes..."
        git -C "$SCRIPT_DIR" pull --ff-only || warn "git pull failed; installing what is here"
    fi
    ONLY_CONFIG=true
fi

# Three folders, by owner (see README, "Making it yours"):
#   $SHARE_DIR   the setup's files: bar, scripts, defaults, templates —
#                replaced wholesale on every update, nothing of yours lives here
#   $CONFIG_DIR  the user's: config, autostart.conf, keybinds.conf, rules.conf,
#                local.conf, env, wallpaper/ — never replaced; the files follow
#                the conffile rule (updated silently if never edited, otherwise
#                kept with ours beside as FILE.new, said once)
#   $STATE_DIR   generated files (palette, theme.conf, themed dunst, kitty
#                colors) and the settings the bar keeps — survive untouched
SHARE_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/buttersway"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/buttersway"

[ "$ONLY_CONFIG" = true ] || clear 2>/dev/null || true
printf '\033[1mbuttersway\033[0m\n\033[2msway for Arch · quickshell bar and settings panel\033[0m\n\n'

# A machine with no login screen yet needs a reboot at the end, not a
# logout: remembered now, before one gets installed
DM_AT_START=$(systemctl is-active display-manager 2>/dev/null || true)

# ─────────────────────────────────────────────
# Keyboard layout: the flag, else the last pick, else ask, else azerty
# ─────────────────────────────────────────────
if [ -z "$LAYOUT" ] && [ -f "$STATE_DIR/keyboard-layout" ]; then
    LAYOUT=$(cat "$STATE_DIR/keyboard-layout")
    case "$LAYOUT" in azerty|qwerty) ;; *) LAYOUT="" ;; esac
fi
if [ -z "$LAYOUT" ]; then
    if [ -t 0 ]; then
        read -r -p "Keyboard layout - azerty or qwerty? [azerty] " LAYOUT || LAYOUT=""
        case "${LAYOUT:-azerty}" in
            q*|Q*) LAYOUT=qwerty ;;
            *) LAYOUT=azerty ;;
        esac
    else
        LAYOUT=azerty
    fi
fi
msg "Keyboard layout: $LAYOUT"

# ─────────────────────────────────────────────
# Packages
# ─────────────────────────────────────────────
PACKAGES=(
    # the compositor is picked below (swayfx when it can be had, else sway)
    xorg-xwayland awww
    base-devel git
    # the bar; bluez, libpulse, xdg-utils, polkit and python back features
    # of the bar (Bluetooth rows, the timer chime, opening links, the
    # Tailscale grant, restoring a kept display layout)
    quickshell qt6-svg qt6-imageformats rofi dunst libnotify btop
    pamixer playerctl brightnessctl wlsunset power-profiles-daemon
    networkmanager network-manager-applet nm-connection-editor qrencode
    bluez bluez-utils libpulse xdg-utils polkit python
    # Wayland tools
    grim slurp swappy wl-clipboard cliphist
    wlr-randr swayidle wlopm
    xdg-desktop-portal xdg-desktop-portal-wlr xdg-desktop-portal-gtk
    xorg-xrdb
    # GTK theming: xsettingsd and gsettings (glib2) carry the theme the
    # wallpaper picker generates; sassc builds the Orchis template
    xsettingsd glib2 sassc polkit-gnome
    # file manager
    thunar thunar-archive-plugin thunar-volman
    gvfs gvfs-smb dialog mtools smbclient cifs-utils unzip
    # audio
    pavucontrol pulsemixer pipewire pipewire-pulse wireplumber
    # utilities; pacman-contrib has checkupdates, the bar's update count
    avahi acpi acpid upower
    fd xdg-user-dirs-gtk fastfetch
    gawk curl wget pacman-contrib starship
    # apps the keys open: terminal, editor, browser
    kitty geany firefox
    # fonts: the bar and rofi use JetBrains Mono, kitty Source Code Pro,
    # sway's titlebars Inter
    noto-fonts noto-fonts-emoji otf-font-awesome
    ttf-jetbrains-mono-nerd ttf-sourcecodepro-nerd inter-font
)

AUR_HELPER=""
if command -v paru >/dev/null 2>&1; then AUR_HELPER=paru
elif command -v yay >/dev/null 2>&1; then AUR_HELPER=yay
fi

# sway or swayfx: whichever is installed stays. On a fresh machine swayfx
# (rounded corners, shadows) when a repo has it (CachyOS does) or an AUR
# helper can build it, else plain sway.
if pacman -Q sway >/dev/null 2>&1 || pacman -Qq swayfx >/dev/null 2>&1; then
    COMPOSITOR=""
elif pacman -Si swayfx >/dev/null 2>&1; then
    COMPOSITOR=swayfx
elif [ -n "$AUR_HELPER" ]; then
    COMPOSITOR=swayfx-aur
else
    COMPOSITOR=sway
fi

if [ "$ONLY_CONFIG" = false ]; then
    msg "Updating the system and installing packages..."
    repo=("${PACKAGES[@]}")
    if [ "$COMPOSITOR" = swayfx ] || [ "$COMPOSITOR" = sway ]; then
        repo+=("$COMPOSITOR")
    fi
    sudo pacman -Syu --needed "${repo[@]}" || die "pacman could not install the packages - it names the problem above"
    if [ "$COMPOSITOR" = swayfx-aur ]; then
        msg "Building swayfx from the AUR with $AUR_HELPER..."
        "$AUR_HELPER" -S --needed swayfx || { warn "swayfx did not build - installing plain sway"; sudo pacman -S --needed sway; }
    fi

    for s in avahi-daemon acpid power-profiles-daemon NetworkManager bluetooth; do
        sudo systemctl enable "$s" 2>/dev/null || warn "could not enable $s"
    done

    # Seat management. sway's libseat prefers a running seatd over logind,
    # but with a display manager the seat belongs to logind, and with two
    # seat managers sway can't become DRM master (a blank session).
    if systemctl is-active --quiet seatd 2>/dev/null; then
        warn "seatd is running alongside logind - disabling it (sway uses logind for the seat)"
        sudo systemctl disable --now seatd
    fi
else
    # --only-config: packages added to the list since your install, without
    # a full upgrade or removing anything; pacman asks before it acts
    missing=()
    for p in "${PACKAGES[@]}"; do
        pacman -Q "$p" >/dev/null 2>&1 || pacman -Qg "$p" >/dev/null 2>&1 || missing+=("$p")
    done
    if [ ${#missing[@]} -gt 0 ]; then
        msg "Installing packages added since your install: ${missing[*]}"
        sudo pacman -S --needed "${missing[@]}" || warn "not installed: ${missing[*]} - sudo pacman -Syu ${missing[*]}"
    fi
fi

# ─────────────────────────────────────────────
# butterpal (the wallpaper picker's palette): a small C program, built
# from its pinned release into /usr/local
# ─────────────────────────────────────────────
BUTTERPAL_TAG=v0.3.2
if [ "$(butterpal --version 2>/dev/null | awk '{print "v" $NF}')" != "$BUTTERPAL_TAG" ]; then
    msg "Building butterpal $BUTTERPAL_TAG..."
    if git -c advice.detachedHead=false clone -q --depth 1 --branch "$BUTTERPAL_TAG" \
            https://justaguy.dev/drew/butterpal.git "$TEMP_DIR/butterpal" \
       && make -C "$TEMP_DIR/butterpal" >/dev/null \
       && sudo make -C "$TEMP_DIR/butterpal" install PREFIX=/usr/local >/dev/null; then
        msg "butterpal installed in /usr/local/bin"
    else
        warn "butterpal did not build - picking a wallpaper won't re-theme the desktop until it does (rerun ./install.sh)"
    fi
fi

# ─────────────────────────────────────────────
# GTK and icon themes, built per user (no root, nothing in /usr):
#   Orchis-Nord-Template  the recolor source scripts/wallpaper-theme copies;
#                         it substitutes this tag's exact hexes, so the tag
#                         is pinned
#   Colloid-*-Dark        the icon schemes its hue table picks between
# ─────────────────────────────────────────────
ORCHIS_TAG=2026-07-07
COLLOID_TAG=2026-08-10
COLLOID_VARIANTS=("-s default" "-t orange" "-t purple" "-t pink" "-s everforest" "-s nord" "-t grey -s dracula")
COLLOID_DIRS=(Colloid-Dark Colloid-Orange-Dark Colloid-Purple-Dark Colloid-Pink-Dark Colloid-Everforest-Dark Colloid-Nord-Dark Colloid-Grey-Dracula-Dark)
ICON_DIR="$HOME/.local/share/icons"

if [ ! -d "$HOME/.themes/Orchis-Nord-Template" ] && [ ! -d /usr/share/themes/Orchis-Nord-Template ]; then
    msg "Building the GTK theme (Orchis $ORCHIS_TAG, Nord)..."
    if command -v sassc >/dev/null 2>&1 \
       && git -c advice.detachedHead=false clone -q --depth 1 --branch "$ORCHIS_TAG" \
            https://github.com/vinceliuice/Orchis-theme.git "$TEMP_DIR/orchis"; then
        mkdir -p "$TEMP_DIR/orchis-out" "$HOME/.themes"
        if (cd "$TEMP_DIR/orchis" && ./install.sh -d "$TEMP_DIR/orchis-out" -c dark -s standard -t default --tweaks nord < <(yes) >/dev/null 2>&1) \
           && [ -d "$TEMP_DIR/orchis-out/Orchis-Dark-Nord" ] \
           && grep -qi '#242932' "$TEMP_DIR/orchis-out/Orchis-Dark-Nord/gtk-3.0/gtk.css"; then
            mv "$TEMP_DIR/orchis-out/Orchis-Dark-Nord" "$HOME/.themes/Orchis-Nord-Template"
            sed -i 's/Orchis-Dark-Nord/Orchis-Nord-Template/g' "$HOME/.themes/Orchis-Nord-Template/index.theme"
        else
            warn "Orchis did not build as expected - GTK apps won't follow the wallpaper (rerun ./install.sh)"
        fi
    else
        warn "Could not fetch Orchis (or sassc is missing) - GTK apps won't follow the wallpaper"
    fi
fi

need_colloid=false
for d in "${COLLOID_DIRS[@]}"; do
    [ -d "$ICON_DIR/$d" ] || [ -d "/usr/share/icons/$d" ] || need_colloid=true
done
if [ "$need_colloid" = true ]; then
    msg "Installing the icon themes (Colloid $COLLOID_TAG)..."
    if git -c advice.detachedHead=false clone -q --depth 1 --branch "$COLLOID_TAG" \
            https://github.com/vinceliuice/Colloid-icon-theme.git "$TEMP_DIR/colloid"; then
        mkdir -p "$ICON_DIR"
        for v in "${COLLOID_VARIANTS[@]}"; do
            # shellcheck disable=SC2086  # each entry is several flags
            (cd "$TEMP_DIR/colloid" && ./install.sh -d "$ICON_DIR" $v >/dev/null 2>&1) \
                || warn "Colloid $v did not install"
        done
    else
        warn "Could not fetch Colloid - icons stay as they are"
    fi
fi

# Seed the GTK settings once: after the first wallpaper pick,
# scripts/wallpaper-theme owns these files
SETTINGS_INI="$HOME/.config/gtk-3.0/settings.ini"
has_gtk()  { [ -d "$HOME/.themes/$1" ] || [ -d "/usr/share/themes/$1" ]; }
has_icon() { [ -d "$ICON_DIR/$1" ] || [ -d "$HOME/.icons/$1" ] || [ -d "/usr/share/icons/$1" ]; }
cur_gtk=$(sed -n 's/^gtk-theme-name=//p' "$SETTINGS_INI" 2>/dev/null || true)
cur_icon=$(sed -n 's/^gtk-icon-theme-name=//p' "$SETTINGS_INI" 2>/dev/null || true)
if has_gtk Orchis-Nord-Template && ! { [ -n "$cur_gtk" ] && has_gtk "$cur_gtk" && [ -n "$cur_icon" ] && has_icon "$cur_icon"; }; then
    msg "Seeding the GTK settings (Orchis-Nord-Template, Colloid-Nord-Dark)..."
    mkdir -p "$HOME/.config/gtk-3.0"
    cat > "$SETTINGS_INI" <<EOF
[Settings]
gtk-theme-name=Orchis-Nord-Template
gtk-icon-theme-name=Colloid-Nord-Dark
gtk-font-name=Sans 10
gtk-cursor-theme-name=Adwaita
gtk-application-prefer-dark-theme=1
EOF
    cat > "$HOME/.xsettingsd" <<EOF
Net/ThemeName "Orchis-Nord-Template"
Net/IconThemeName "Colloid-Nord-Dark"
Gtk/FontName "Sans 10"
Gtk/CursorThemeName "Adwaita"
EOF
    GSET=(gsettings)
    [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] || GSET=(dbus-run-session -- gsettings)
    "${GSET[@]}" set org.gnome.desktop.interface gtk-theme Orchis-Nord-Template 2>/dev/null || true
    "${GSET[@]}" set org.gnome.desktop.interface icon-theme Colloid-Nord-Dark 2>/dev/null || true
    "${GSET[@]}" set org.gnome.desktop.interface color-scheme prefer-dark 2>/dev/null || true
fi

# ─────────────────────────────────────────────
# The setup's files
# ─────────────────────────────────────────────

# A sway config that isn't this setup's (the earlier waybar/wofi one of
# this repo, or one of your own) has nothing these files can take over:
# move it aside whole, the wallpapers come along. Ours is known by the
# shipped record.
BACKUP_DIR=""
if [ -d "$CONFIG_DIR" ] && [ -n "$(ls -A "$CONFIG_DIR" 2>/dev/null)" ] && [ ! -f "$STATE_DIR/shipped/config" ]; then
    BACKUP_DIR="$CONFIG_DIR.bak.$(date +%Y%m%d-%H%M%S)"
    while [ -e "$BACKUP_DIR" ]; do BACKUP_DIR="$BACKUP_DIR-1"; done
    msg "A sway config of another setup found - moving it to $BACKUP_DIR"
    mv "$CONFIG_DIR" "$BACKUP_DIR"
    mkdir -p "$CONFIG_DIR"
    [ -d "$BACKUP_DIR/wallpaper" ] && mv "$BACKUP_DIR/wallpaper" "$CONFIG_DIR/wallpaper"
fi
mkdir -p "$SHARE_DIR" "$CONFIG_DIR" "$STATE_DIR/shipped"

msg "Setting up configuration..."
rm -rf "$SHARE_DIR"
mkdir -p "$SHARE_DIR"
cp -r "$SCRIPT_DIR"/share/* "$SHARE_DIR"/ || die "Failed to copy the setup's files"
chmod +x "$SHARE_DIR"/scripts/*

# Ours, as this layout wants it: the repo's keybinds.conf is AZERTY; for
# QWERTY the top row (workspaces), the key left of 1 and the one right of
# comma get their QWERTY names. The rest is the same for both.
SHIP="$TEMP_DIR/config"
cp -r "$SCRIPT_DIR/config" "$SHIP"
if [ "$LAYOUT" = qwerty ]; then
    perl -pi -e '
        BEGIN {
            @a = qw(ampersand eacute quotedbl apostrophe parenleft minus egrave underscore ccedilla agrave parenright equal);
            @q = qw(1 2 3 4 5 6 7 8 9 0 minus equal);
            @m{@a} = @q;
        }
        if (/^bindsym \$mod\+(?:Shift\+)?(\S+) (?:move container to )?workspace number \d+/ && exists $m{$1}) {
            my $k = $1; s/^(bindsym \$mod\+(?:Shift\+)?)\Q$k\E /$1$m{$k} /;
        }
        s/^(bindsym \$mod\+)twosuperior /$1grave /;
        s/^(bindsym \$mod\+(?:Shift\+)?)semicolon /$1period /;
    ' "$SHIP/keybinds.conf"
fi

# The user's files, the conffile way. "Never edited" is known from the
# copy of what was shipped last time, kept in the state folder.
for f in config autostart.conf keybinds.conf rules.conf local.conf env; do
    ours="$SHIP/$f"; theirs="$CONFIG_DIR/$f"; prev="$STATE_DIR/shipped/$f"
    if [ ! -f "$theirs" ]; then
        cp "$ours" "$theirs"                              # first time: ours
    elif cmp -s "$theirs" "$ours"; then
        :                                                 # identical already
    elif [ -f "$prev" ] && cmp -s "$theirs" "$prev"; then
        cp "$ours" "$theirs"                              # never edited: ours, silently
    elif [ -f "$prev" ] && cmp -s "$ours" "$prev"; then
        :                                                 # edited, ours unchanged: theirs
    elif [ -f "$theirs.new" ] && cmp -s "$theirs.new" "$ours"; then
        :                                                 # same .new as last time, said already
    else
        cp "$ours" "$theirs.new"                          # edited and ours changed: theirs stays
        KEPT_NEW+=("$f")
    fi
done
if [ ${#KEPT_NEW[@]} -gt 0 ]; then
    msg "Kept your ${KEPT_NEW[*]}; the new defaults are beside as .new"
fi
PREV_COMMIT=$(cat "$STATE_DIR/shipped/commit" 2>/dev/null || true)
cp "$SHIP"/{config,autostart.conf,keybinds.conf,rules.conf,local.conf,env} "$STATE_DIR/shipped/"
# where it came from, for scripts/setup-update (the command menu's
# "Update setup"); a zip download has no record and the entry says so
if git -C "$SCRIPT_DIR" rev-parse HEAD >/dev/null 2>&1; then
    remote=$(git -C "$SCRIPT_DIR" remote get-url origin 2>/dev/null || true)
    git -C "$SCRIPT_DIR" rev-parse HEAD > "$STATE_DIR/shipped/commit"
    git -C "$SCRIPT_DIR" rev-parse --abbrev-ref HEAD > "$STATE_DIR/shipped/branch"
    echo "$remote" > "$STATE_DIR/shipped/remote"
    echo "$SCRIPT_DIR" > "$STATE_DIR/shipped/source"
else
    rm -f "$STATE_DIR/shipped/commit" "$STATE_DIR/shipped/branch" "$STATE_DIR/shipped/remote" "$STATE_DIR/shipped/source"
fi
# shellcheck disable=SC2016  # written literally, expanded at login
grep -q '^BUTTERSWAY_STATE_DIR=' "$CONFIG_DIR/env" || printf '\nBUTTERSWAY_STATE_DIR=${XDG_STATE_HOME:-$HOME/.local/state}/buttersway\n' >> "$CONFIG_DIR/env"
# files sway's config includes have to exist before the first login; the
# bar writes tweaks.conf and outputs.conf from then on
[ -f "$STATE_DIR/tweaks.conf" ] || printf '# written by the bar'"'"'s Layout tab; defaults.conf includes it\n' > "$STATE_DIR/tweaks.conf"
[ -f "$STATE_DIR/outputs.conf" ] || printf '# written by the bar'"'"'s Displays card; defaults.conf includes it\n' > "$STATE_DIR/outputs.conf"

# The keyboard layout, for sway and for the keybinds editor
echo "$LAYOUT" > "$STATE_DIR/keyboard-layout"
printf '# written by install.sh (--layout=%s); an xkb_layout line in local.conf wins\ninput type:keyboard xkb_layout %s\n' \
    "$LAYOUT" "$([ "$LAYOUT" = azerty ] && echo fr || echo us)" > "$STATE_DIR/keyboard.conf"

# SwayFX's extras, only when swayfx is the sway installed
if pacman -Qq swayfx >/dev/null 2>&1 || pacman -Qq swayfx-git >/dev/null 2>&1; then
    cat > "$STATE_DIR/fx.conf" <<'EOF'
# written by install.sh: swayfx is installed. Override in local.conf.
corner_radius 8
shadows enable
shadows_on_csd disable
shadow_blur_radius 12
shadow_color #00000066
blur disable
EOF
else
    printf '# written by install.sh: plain sway, no SwayFX extras\n' > "$STATE_DIR/fx.conf"
fi

# Generated files: the default look, written from the default wallpaper.
# A pick rewrites them all, so they follow the conffile rule without the
# .new: replaced while they still equal what was shipped last time, left
# alone after a pick.
mkdir -p "$STATE_DIR/shipped/state"
generated() {        # <ours> <name> <path in the repo at the old commit>
    local ours="$1" theirs="$STATE_DIR/$2" prev="$STATE_DIR/shipped/state/$2"
    if [ ! -e "$theirs" ]; then
        cp "$ours" "$theirs"
    elif [ -f "$prev" ]; then
        cmp -s "$theirs" "$prev" && cp "$ours" "$theirs"
    elif [ -n "$PREV_COMMIT" ] && git -C "$SCRIPT_DIR" show "$PREV_COMMIT:$3" 2>/dev/null | cmp -s - "$theirs"; then
        cp "$ours" "$theirs"
    fi
    cp "$ours" "$prev"
}
for f in "$SCRIPT_DIR"/state/*; do
    generated "$f" "$(basename "$f")" "state/$(basename "$f")"
done
generated "$SHARE_DIR/dunst/dunstrc" dunstrc share/dunst/dunstrc

# The login entry. buttersway-session reads $CONFIG_DIR/env, then starts
# sway, so what sway spawns inherits it (kitty's own config, the state
# folder).
NEEDS_LOGOUT=false
if ! cmp -s "$SCRIPT_DIR/buttersway-session" /usr/local/bin/buttersway-session; then
    sudo install -Dm755 "$SCRIPT_DIR/buttersway-session" /usr/local/bin/buttersway-session
    NEEDS_LOGOUT=true
fi
if ! cmp -s "$SCRIPT_DIR/buttersway.desktop" /usr/share/wayland-sessions/buttersway.desktop; then
    sudo install -Dm644 "$SCRIPT_DIR/buttersway.desktop" /usr/share/wayland-sessions/buttersway.desktop
fi

# Inside a VM, virtio-gpu renders the hardware cursor upside down or not at
# all: a software cursor, through the session env file
if systemd-detect-virt -q --vm 2>/dev/null; then
    msg "Virtual machine detected ($(systemd-detect-virt)) - enabling software cursor"
    sed -i 's|^#WLR_NO_HARDWARE_CURSORS=1$|WLR_NO_HARDWARE_CURSORS=1|' "$CONFIG_DIR/env"
fi

# dunst is started with -config from autostart.conf; the symlink covers the
# D-Bus-activated case. A dunstrc of your own is left alone
if [ ! -e ~/.config/dunst/dunstrc ] || [ -L ~/.config/dunst/dunstrc ]; then
    mkdir -p ~/.config/dunst
    ln -sfn "$STATE_DIR/dunstrc" ~/.config/dunst/dunstrc
fi
if [ ! -e ~/.config/swappy/config ] || [ -L ~/.config/swappy/config ]; then
    mkdir -p ~/.config/swappy
    ln -sfn "$SHARE_DIR/swappy/config" ~/.config/swappy/config
fi
# a second notification daemon could answer D-Bus before dunst starts
if pacman -Q mako >/dev/null 2>&1; then
    warn "mako is installed beside dunst: a notification sent before dunst starts may wake mako instead. Remove it with: sudo pacman -Rns mako"
fi

command -v xdg-user-dirs-update >/dev/null && xdg-user-dirs-update
# thunar handles folders (the wallpaper picker opens one through xdg-open);
# a full install only, so an update leaves your choices alone
if [ "$ONLY_CONFIG" = false ] && command -v xdg-mime >/dev/null; then
    xdg-mime default thunar.desktop inode/directory
fi
mkdir -p ~/Screenshots

# Wallpapers: the collection the picker shows, cloned once, plus this
# repo's own; the default has to exist for the first login
if [ ! -d "$CONFIG_DIR/wallpaper" ]; then
    msg "Downloading the wallpaper collection..."
    if git clone --depth 1 --progress https://github.com/drewgrif/wallpapers.git "$CONFIG_DIR/wallpaper"; then
        rm -rf "$CONFIG_DIR/wallpaper/.git"
    else
        warn "Failed to clone wallpapers - the default one is fetched on its own below"
    fi
fi
mkdir -p "$CONFIG_DIR/wallpaper"
[ -f "$CONFIG_DIR/wallpaper/current.jpg" ] || cp "$SCRIPT_DIR/current.jpg" "$CONFIG_DIR/wallpaper/current.jpg"
DEFAULT_WALLPAPER=buttersway-twilight.png
if [ ! -f "$CONFIG_DIR/wallpaper/$DEFAULT_WALLPAPER" ]; then
    wget -qO "$CONFIG_DIR/wallpaper/$DEFAULT_WALLPAPER" "https://raw.githubusercontent.com/drewgrif/wallpapers/main/$DEFAULT_WALLPAPER" \
        || { rm -f "$CONFIG_DIR/wallpaper/$DEFAULT_WALLPAPER"; warn "could not fetch the default wallpaper ($DEFAULT_WALLPAPER); pick one from the bar"; }
fi

# Starship prompt in bash (kitty starts bash); only when not set up yet
if [ "$ONLY_CONFIG" = false ] && command -v starship >/dev/null 2>&1 && ! grep -q 'starship init bash' "$HOME/.bashrc" 2>/dev/null; then
    msg "Enabling the starship prompt in ~/.bashrc"
    mkdir -p "$HOME/.config/starship"
    [ -f "$HOME/.config/starship/starship.toml" ] || starship preset bracketed-segments -o "$HOME/.config/starship/starship.toml"
    {
        echo ''
        echo '# Starship prompt (added by sway-configs-arch install.sh)'
        # shellcheck disable=SC2016  # expanded by bash at login
        echo 'export STARSHIP_CONFIG="$HOME/.config/starship/starship.toml"'
        # shellcheck disable=SC2016
        echo 'eval "$(starship init bash)"'
    } >> "$HOME/.bashrc"
fi

# ─────────────────────────────────────────────
# Login screen: an existing one stays; otherwise SDDM (with the Sugar
# Candy theme when it can be had from the AUR), asked first
# ─────────────────────────────────────────────
detect_display_manager() {
    local m
    for m in sddm gdm greetd lightdm ly emptty plasmalogin; do
        if systemctl is-enabled --quiet "$m.service" 2>/dev/null; then
            echo "$m"; return
        fi
    done
}
if [ "$ONLY_CONFIG" = false ] && command -v systemctl >/dev/null 2>&1; then
    dm=$(detect_display_manager)
    if [ -n "$dm" ]; then
        msg "Login screen: $dm (left as it is) - pick 'buttersway' in its session menu"
    elif [ -t 0 ]; then
        read -r -p "No login screen is enabled. Install SDDM? [Y/n] " REPLY || REPLY=n
        if [[ ! $REPLY =~ ^[Nn] ]]; then
            sudo pacman -S --needed sddm qt5-graphicaleffects qt5-quickcontrols2 qt5-svg || warn "SDDM did not install"
            if [ -n "$AUR_HELPER" ] && "$AUR_HELPER" -S --needed sddm-sugar-candy-git; then
                sudo install -d -m 755 /etc/sddm.conf.d
                printf '[Theme]\nCurrent=sugar-candy\n' | sudo tee /etc/sddm.conf.d/99-sway-configs-arch.conf >/dev/null
            fi
            sudo localectl set-x11-keymap "$([ "$LAYOUT" = azerty ] && echo fr || echo us)" || true
            if pacman -Q sddm >/dev/null 2>&1; then
                sudo systemctl enable sddm.service
            fi
        fi
    else
        msg "No login screen is enabled: start it from a TTY with buttersway-session"
    fi
fi

# NVIDIA: kernel modesetting and the environment it needs
cp "$SCRIPT_DIR/nvidia-setup.sh" "$HOME/nvidia-setup.sh" && chmod +x "$HOME/nvidia-setup.sh"
if [ "$ONLY_CONFIG" = false ] && [ ! -f /run/host/container-manager ] && [ -d /sys/class/drm ]; then
    bash "$SCRIPT_DIR/nvidia-setup.sh" || warn "NVIDIA setup skipped"
fi

# Run from inside the session (Update setup): finish the job here, so the
# new files are live without a logout
LIVE=false
if [ "$ONLY_CONFIG" = true ] && [ -n "${WAYLAND_DISPLAY:-}" ] && pgrep -x -u "$USER" sway >/dev/null 2>&1; then
    LIVE=true
    "$SHARE_DIR/scripts/sway-ipc" exec "$SHARE_DIR/scripts/bar restart" >/dev/null 2>&1 \
        || ("$SHARE_DIR/scripts/bar" restart >/dev/null 2>&1 &)
    "$SHARE_DIR/scripts/sway-ipc" reload >/dev/null 2>&1 || warn "sway did not reload its config; Super + Shift + r"
fi

echo -e "\n${GREEN}Installation complete!${NC}"
if [ -n "$BACKUP_DIR" ]; then
    echo "Your previous sway config is in $BACKUP_DIR"
fi
if [ "$LIVE" = true ] && { [ -n "$BACKUP_DIR" ] || [ "$NEEDS_LOGOUT" = true ]; }; then
    echo "1. sway reloaded and the bar restarted; log out and back in once (choose 'buttersway') so terminals find their colors"
elif [ "$LIVE" = true ]; then
    echo "1. sway reloaded and the bar restarted: the update is live"
elif [ "$DM_AT_START" = active ] || [ "$ONLY_CONFIG" = true ]; then
    echo "1. Log out and select 'buttersway' at the login screen"
else
    echo "1. Reboot, then select 'buttersway' at the login screen"
fi
echo "2. Super + / shows the keybindings; the settings panel has keybinds, rules, layout, bar, wallpaper and displays"
echo "3. Super + Space for the application launcher"
echo "4. Super + Shift + p for the wallpaper picker (re-themes the desktop from the image)"
echo "5. Super + Shift + m for the command menu"
echo "To update later: 'Update setup' in the command menu (or ./install.sh --update)"
echo "Installation log: $LOG_FILE"
