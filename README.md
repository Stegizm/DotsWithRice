<div align="center">

<img src="assets/logo.png" alt="DWR Launcher logo" width="160">

# DWR Launcher

**DotsWithRice Launcher** — a terminal-based Hyprland dots installer and hybrid GPU helper.

Built for **Arch Linux and Arch-based** systems that start without a desktop environment.

![status](https://img.shields.io/badge/status-RC-yellow)
![version](https://img.shields.io/badge/version-0.3.3-blue)
![platform](https://img.shields.io/badge/platform-Arch%20%7C%20Arch--based%20distros-blue)
![shell](https://img.shields.io/badge/bash-5.x-4EAA25)
![license](https://img.shields.io/badge/license-GPLv3-blue)

</div>

---

## Table of contents

- [Overview](#overview)
- [Features](#features)
- [Requirements](#requirements)
- [Installation](#installation)
- [Usage](#usage)
- [Installation presets](#installation-presets)
- [Login manager](#login-manager)
- [Bundled dots collections](#bundled-dots-collections)
- [Collection details](#collection-details)
- [Search](#search)
- [Niri and PrismLand](#niri-and-prismland)
- [Plugins & QoL](#plugins--qol)
- [How it works](#how-it-works)
- [Switching dots and ownership](#switching-dots-and-ownership)
- [Manifest format](#manifest-format)
- [Hybrid GPU](#hybrid-gpu)
- [Gaming](#gaming)
- [Backup and rollback](#backup-and-rollback)
- [Directory layout](#directory-layout)
- [Troubleshooting](#troubleshooting)
- [Contributing](#contributing)
- [License](#license)

---

## Overview

DWR Launcher is a single, dependency-light Bash application that installs Hyprland
dotfiles ("dots") on a bare Arch system. Pick a dots collection, choose an
installation preset, confirm, and the launcher handles packages, configuration
files, a login manager if needed, and hybrid GPU power management.

It is designed to be re-runnable: you can switch from one dots collection to
another without losing your own files, and every destructive step is backed up.

> Release candidate (RC). Curated dots currently use their upstream installers;
> the manifest-based installer is the extensible path for verified collections.
> See [CHANGELOG.md](CHANGELOG.md) for the v0.3.2 changes.

---

## Features

- **Pure Bash + ANSI UI** — no `gum`, `whiptail`, or `fzf` dependency.
- **Install / switch / uninstall** — full lifecycle from one menu.
- **Preset-driven installs** — Minimal, Daily driver, Gaming, Developer, All-in-one, or Custom.
- **Hyprland plugins & QoL** — `hyprpm` plugin build/enable plus a multi-select
  quality-of-life package installer under the **Plugins & QoL** menu.
- **Niri support** — compositor-aware presets, Niri + Dux Shell essentials,
  `niri-session` login and a ready PrismLand profile.
- **Ownership tracking** — only files placed by the launcher are removed on switch;
  your own files are preserved.
- **Hybrid GPU support** — desktop on the iGPU, games on the NVIDIA dGPU via PRIME
  render offload, or full GPU modes via `envycontrol`.
- **NVIDIA RTD3 power management** — runtime D3, `nvidia-powerd`, suspend services,
  safe defaults for Ada/Ampere laptops.
- **Power profiles** — `power-profiles-daemon` with TLP/auto-cpufreq conflict detection.
- **Backups and rollback** — a backup is taken before every install/removal.
- **Idempotent and previewable** — `--dry-run` prints the plan without changes.

---

## Requirements

| Requirement | Notes |
|-------------|-------|
| Arch or `ID_LIKE=arch` | Arch-based distributions |
| `x86_64` | 32-bit is untested |
| `sudo`, `git`, `curl` | Used during installation |
| AUR helper | `paru`/`yay`; if missing, `paru-bin` is bootstrapped (with confirmation) |

Manjaro is out of scope (different repositories/AUR behavior).

---

## Installation

```bash
git clone https://github.com/Stegizm/DotsWithRice.git
cd DotsWithRice
./launcher.sh
```

Git preserves the executable bit, so `chmod +x` is not required after a clone.
If you downloaded a ZIP archive instead, run `chmod +x launcher.sh` once.

The first run performs preflight checks, then shows dots selection, preset
selection, a summary, and a confirmation prompt.

Install the CLI tools system-wide (recommended):

```bash
./launcher.sh --install-tools
```

This installs `dwr`, `game-run`, `gpu-doctor`, and `gpu-mode` into `/usr/local/bin`.

---

## Usage

### Interactive

```bash
./launcher.sh
```

Main menu:

```
Install dots
Switch dots - remove current, install new
Uninstall dots - clean the current setup
Search dots - local registry and GitHub
GPU / power settings - offload, full mode, diagnostics
Plugins & QoL - plugins, Dux Shell setup and quality-of-life packages
Status and diagnostics - system summary
Settings - default behavior
Exit
```

While selecting a dots collection, highlight an entry and press `i` to open its
summary and evaluation details. Arrow keys or `j`/`k` move the selection, Enter
installs, and `q` cancels.

### Command line

| Command | Description |
|---------|-------------|
| `./launcher.sh --list` | List dots collections with evaluation |
| `./launcher.sh --info <id\|ref>` | Show details and evaluation for one entry |
| `./launcher.sh --search <word>` | Search local dots and GitHub |
| `./launcher.sh --search <word> --compositor niri` | Search Niri dots on GitHub |
| `./launcher.sh --install <id\|ref>` | Install dots (id, manifest path, or URL) |
| `./launcher.sh --compositor niri` | Use Niri for compositor-aware actions |
| `./launcher.sh --install end4 --preset gaming` | Install with a preset, non-interactively |
| `./launcher.sh --install end4 --preset daily --login-manager greetd` | Pick the login manager non-interactively |
| `./launcher.sh --switch` | Remove current dots and install new ones |
| `./launcher.sh --uninstall` | Remove installed dots |
| `./launcher.sh --gpu offload` | Desktop on iGPU, games offloaded to dGPU (recommended) |
| `./launcher.sh --gpu nvidia` | Full NVIDIA mode (envycontrol, reboot) |
| `./launcher.sh --gpu integrated` | Integrated-only mode |
| `./launcher.sh --gpu hybrid` | Hybrid mode |
| `./launcher.sh --gpu-doctor` | GPU diagnostics |
| `./launcher.sh --settings` | Settings menu |
| `./launcher.sh --install-tools` | Install CLI tools |
| `./launcher.sh --rollback[=DIR]` | Restore a backup |
| `./launcher.sh --self-test` | Validate libs/manifests |

General flags: `--dry-run`, `-y/--yes`, `-h/--help`, `-V/--version`.

---

## Installation presets

After selecting dots, choose a preset. The preset decides which supporting
packages are installed alongside the dots.

| Preset | What it adds |
|--------|--------------|
| **Minimal** | Dots only. Still asks you to choose a login manager if none is present. |
| **Daily driver** | Base desktop stack (PipeWire, NetworkManager, Bluetooth, portals, fonts, Kitty) and the chosen login manager. |
| **Gaming** | Daily driver + the full gaming stack (Steam, Lutris, Heroic/Faugus, Mangohud, Goverlay, Gamescope, Wine, Proton, 32-bit libraries and launchers). |
| **Developer** | Daily driver + `base-devel`, `git`, `neovim`, `tmux`, `ripgrep`, `fd`, `fzf`, `jq`. |
| **All-in-one** | Daily driver + full gaming stack + developer tools. |
| **Custom** | Prompts individually for each optional component. |

Example:

```bash
./launcher.sh --install end4 --preset gaming
./launcher.sh --install end4 --preset all-in-one
./launcher.sh --install end4 --preset minimal --dry-run
```

For **Hyprland** dots, all presets except **Minimal** silently install `hyprpm`
(which pulls Hyprland), build the official plugin repository, and install
`hyprmod` (the Hyprland settings app). For **Niri** dots they install `niri`,
`dux-shell` and the Niri portals instead. Nothing is printed in the TUI. The
minimal preset stays dots-only. Other QoL packages are never installed by
presets; use the Plugins & QoL menu instead.

If a dots declares its own login manager (for example Caelestia uses greetd),
the presets skip the login manager picker and the launcher installs the declared
login manager instead.

The GPU mode is chosen separately (GPU/power menu or `--gpu`). A manifest can
suggest a default with `gpu_mode=offload|nvidia`.

---

## Login manager

After choosing a preset, the launcher checks for a display manager:

- If one is already enabled, it is kept.
- If the dots declares its own login manager (Caelestia → greetd + tuigreet), it
  is installed automatically and the picker is skipped.
- Otherwise you choose one: **SDDM**, **greetd + tuigreet**, **Ly**,
  **LightDM + GTK greeter**, **GDM**, or **None (TTY)**.
- With `--yes` and no `--login-manager`, SDDM is used.
- Non-interactive flag:
  `--login-manager sddm|greetd|ly|lightdm|gdm|none`.

Conflicting display managers are disabled and the chosen service is enabled.
For greetd, the launcher writes `/etc/greetd/config.toml` with
`tuigreet --time --remember --cmd Hyprland` for Hyprland dots and
`--cmd niri-session` for Niri dots.

---

## Bundled dots collections

Run `./launcher.sh --list` for the current registry and evaluation columns, or
`./launcher.sh --info <id>` for a single entry.

| ID | Collection | Type | Difficulty | Purpose | Ready |
|----|------------|------|------------|---------|-------|
| `end4` | end-4 dots-hyprland | dots | medium | aesthetic, daily, quickshell | ready |
| `ml4w` | ML4W dotfiles | dots | easy | daily, beginner, productivity | ready |
| `jakoolit` | JaKooLit Hyprland-Dots | dots | easy | daily, theming, beginner | ready |
| `hyde` | HyDE | dots | medium | aesthetic, theming, media | ready |
| `elifouts` | elifouts Dotfiles | dots | medium | aesthetic, daily, theming | ready |
| `43pr` | 43PR dotfiles | dots | medium | daily, productivity, quickshell | ready |
| `christitus` | Chris Titus Hyprland | dots | easy | minimal, beginner, keyboard | partial |
| `soldoes` | SolDoesTech Hyprland | dots | easy | minimal, beginner, low-resource | partial |
| `caelestia` | Caelestia | dots | medium | aesthetic, material-you, quickshell | ready |
| `archeclipse` | ArchEclipse | dots | easy | daily, performance, theming | ready |
| `sh1zicus` | sh1zicus dots-hyprland | dots | medium | aesthetic, quickshell, theming | partial |
| `flick0` | Flick0 dotfiles (Yorha) | dots | medium | aesthetic, theming, shell | partial |
| `colorshell` | Colorshell | shell | medium | shell, theming, aesthetic | partial |
| `noctalia` | Noctalia | shell | medium | shell, aesthetic | partial |
| `nwg-shell` | nwg-shell | meta | easy | daily, accessibility, productivity | ready |
| `prismland` | PrismLand | meta | easy | daily, aesthetic | ready |

`type` explains what an entry is:

- **dots** — a complete desktop configuration.
- **shell** — only the bar/panel/launcher layer; pair it with your Hyprland setup.
- **meta** — an installer/meta package that pulls a set of components and default configs.

`readiness` is the turnkey rating: `ready` installs a working desktop in one go,
`partial` installs the core but expects manual integration or tuning, and
`manual` means configuration only.

Most bundled entries use their upstream installers. The launcher clones the
repository, runs the verified installer, snapshots new user files for
best-effort ownership tracking, and (for command/unknown installers) backs up
`~/.config` first. Upstream scripts can change; inspect the plan with
`./launcher.sh --dry-run --install <id> --preset minimal`.

A demo entry (`example`) installs no packages and only writes a harmless file,
which is useful for testing the launcher safely.

### External collections (not bundled)

Some frequently requested names are not Hyprland dotfiles, or are no longer
available:

| Name | Repository | Reason |
|------|------------|--------|
| saimoomedits | <https://github.com/saimoomedits/dotfiles> | AwesomeWM configuration, not Hyprland |
| rxyhn | <https://github.com/fc4419039/awesome-rxyhn-remix> (mirror) | The original `rxyhn/yoru` was AwesomeWM and the upstream account was removed |
| b00f | <https://github.com/b00f> | No dotfiles repository (mostly blockchain projects) |

---

## Collection details

The same information is available in the terminal with `./launcher.sh --info <id>`
or by pressing `i` on a highlighted entry in the dots selector.

### end4 — end-4 dots-hyprland
Feature-rich, usability-first Hyprland dots built around Quickshell and a large set of themed apps.

- **Includes:** Hyprland config, Quickshell shell and widgets, launcher, terminal theming, wallpapers, fonts and many app configs.
- **After install:** The upstream installer asks several questions about optional components before it writes files. It installs most packages from the official repos and the AUR, then copies configuration into `~/.config`. No login manager is installed, so start Hyprland from a TTY or add your own. A reboot is recommended when the script finishes.
- **Notes:** Third-party installer; review the prompts before continuing.

### ml4w — ML4W dotfiles
The ML4W OS dotfiles: a polished, beginner-friendly Hyprland desktop by Stephan Raabe.

- **Includes:** Hyprland config, Waybar, launcher, hyprlock, wallpapers, theming, helper scripts and an updater.
- **After install:** The installer guides you through the setup, installs the required packages and copies the configuration into your home directory. It is one of the most turnkey options and aims for a working desktop with minimal manual work. Some optional components and themes are selected during the install. A login manager is installed only if you choose it.
- **Notes:** Best all-round choice for newcomers.

### jakoolit — JaKooLit Hyprland-Dots
JaKooLit's distro-friendly Hyprland dotfiles with an interactive installer and many themes.

- **Includes:** Hyprland config, Waybar, Rofi, Kitty, hyprlock, theming and multiple colour schemes.
- **After install:** The installer detects your distro and GPU, then asks which components and optional apps to install. Packages come from the official repos and the AUR. Your existing configuration is backed up before files are copied into `~/.config`. The result is a complete themed desktop; no login manager is installed by default.
- **Notes:** Interactive; choose components carefully.

### hyde — HyDE
HyDE: a large, theme-driven Hyprland environment with widgets, dynamic wallpapers and many optional apps.

- **Includes:** Hyprland config, Waybar, widgets, themes, wallpapers, launchers and many optional apps.
- **After install:** HyDE installs a large package set from the official repos and the AUR and overwrites the relevant files in `~/.config`. The installer is interactive and lets you pick themes and optional applications. You get a heavily themed desktop with a theme switcher. Some features depend on optional packages you may need to add; no login manager is included.
- **Notes:** Large install; can take a while.

### elifouts — elifouts Dotfiles
Hyprland dotfiles for Arch with an interactive installer offering full and standalone component installs.

- **Includes:** Hyprland config, Waybar or Quickshell bars, Kitty, themes and optional app configs.
- **After install:** The installer shows a menu: full install, a standalone bar, or standalone extras. It installs the needed packages and copies configuration into `~/.config` with backups. Choose the full option for a complete desktop, or the standalone options to add a single component to an existing setup. No login manager is installed.
- **Notes:** Good for partial installs too.

### 43pr — 43PR dotfiles
A modern Hyprland and Quickshell setup for Arch-based distributions that symlinks the repo into `~/.config`.

- **Includes:** Hyprland config, Quickshell shell, Waybar, launcher, terminal theming and package lists.
- **After install:** The installer splits a package list into official-repo and AUR packages and installs each with the right tool. It symlinks this repository's configuration into `~/.config` instead of copying it, so edits affect the repo directly. A missing package does not abort the whole install; a summary is shown at the end. No login manager is installed.
- **Notes:** Symlinked config; keep the repo in place.

### christitus — Chris Titus Hyprland
A minimal, no-frills Hyprland installer and base configuration from Chris Titus Tech.

- **Includes:** Hyprland config, Waybar, Rofi/Wofi, Kitty, basic keybinds and a small set of utilities.
- **After install:** The script installs a compact base of packages and copies a simple configuration into `~/.config`. It is intended for a fresh system and leaves the desktop mostly plain, so expect to add themes and extra apps yourself. There is limited error handling and few prompts. No login manager is installed.
- **Notes:** Minimal base; manual tuning expected.

### soldoes — SolDoesTech Hyprland
A quick Hyprland setup script for a fresh Arch system by SolDoesTech.

- **Includes:** Hyprland config, Waybar, Wofi, Kitty, hyprlock/swaylock, Mako and basic utilities.
- **After install:** The script installs a fixed set of packages with little error checking and copies configuration into `~/.config`. It is designed for a clean, fresh system, so running it on an existing setup may overwrite files. There are almost no prompts; review the script first if you care about what it changes. No login manager is installed.
- **Notes:** Fresh-system oriented; review first.

### caelestia — Caelestia
Material You-style Hyprland dots that include the Caelestia shell and are installed through the caelestia CLI.

- **Includes:** Hyprland config, the Caelestia/Quickshell shell, Material You colour generation, app themes and the caelestia CLI.
- **After install:** The launcher installs the `caelestia-cli` AUR package and then runs `caelestia install`, which installs the shell and dotfiles and generates a colour scheme. Because everything is managed by the CLI, updates and customisation go through `caelestia` commands instead of editing files by hand. Caelestia does not ship a login manager, so the launcher **automatically installs greetd + tuigreet** (the author's recommendation) and configures greetd to start Hyprland. Presets skip their own login manager for this entry. A reboot is recommended.
- **Notes:** CLI-managed; includes the Caelestia shell; greetd + tuigreet are installed automatically.

### archeclipse — ArchEclipse
ArchEclipse: a polished, performance-focused Arch + Hyprland + Quickshell desktop with a one-command installer.

- **Includes:** Hyprland config, Quickshell widgets, theming, scripts for screenshots, recording, clipboard, wallpapers and an updater.
- **After install:** The Python installer clones the configuration into `~/.config`, installs the required packages automatically and sets up helper scripts. It is one of the easiest options: answer a few prompts and you get a themed, daily-drivable desktop. The same installer can update an existing ArchEclipse install later. No login manager is installed by default.
- **Notes:** Python installer; auto-installs dependencies.

### sh1zicus — sh1zicus dots-hyprland
A Quickshell-based fork of the end-4 dots with a setup script and git submodules.

- **Includes:** Hyprland config, the Quickshell (illogical-impulse) shell, widgets, theming and app configs.
- **After install:** The setup script must be run as `setup install` and it pulls additional git submodules before copying configuration into `~/.config`. Expect an experience close to end-4 with a Quickshell shell. Because it is a small fork, some components may lag behind upstream. No login manager is installed.
- **Notes:** Fork of end-4; requires submodules.

### flick0 — Flick0 dotfiles (Yorha)
Flick0's Hyprland dots; the Yorha theme branch ships an install script and an AGS shell.

- **Repo:** <https://github.com/flickowoa/dotfiles> (the old `flick0` URL redirects here)
- **Includes:** Hyprland config, AGS/GTK shell and widgets, Foot terminal, wallpapers, themes and helper scripts.
- **After install:** The installer uses an AUR helper (paru) to install `hyprland-git`, the AGS shell, plugins and theming tools, then copies the configuration into `~/.config` and clones the Yorha theme. It needs base-devel and an AUR helper; the launcher makes sure paru is available first. Review the script because it installs a fair amount of AUR software. No login manager is installed.
- **Notes:** Yorha theme branch; other themes live on branches such as zephyr, aurora, dreamy and cherry.

### colorshell — Colorshell
Colorshell: a colourful AGS/GTK4 shell for Hyprland. This is a shell component, not a full desktop.

- **Includes:** GTK4/AGS shell, bar/panel, launcher and desktop widgets.
- **After install:** The install script builds and installs Colorshell into your user directories and adds a desktop entry. It does not install Hyprland or a full dotfiles set, so you must already run Hyprland and wire the shell into your configuration. You will likely need a startup rule or keybind to launch it. Expect some manual integration after the install.
- **Notes:** Shell only; an existing Hyprland setup is required.

### noctalia — Noctalia
Noctalia: a sleek desktop shell for Wayland compositors including Hyprland.

- **Repo:** <https://github.com/noctalia-dev/noctalia>
- **Includes:** Bar, widgets, dock, launcher, control centre, notifications, wallpaper, lock screen, clipboard history and OSDs.
- **After install:** The launcher installs the `noctalia-git` AUR package (CachyOS ships `noctalia` directly). It does not install Hyprland or a full dotfiles set, so add the shell to your Hyprland startup and configure it through Noctalia's own settings. Expect some manual integration after the install.
- **Notes:** Shell only; an existing Hyprland setup is required.

### nwg-shell — nwg-shell
nwg-shell: a GTK3 shell and meta package that also works with Hyprland, installed from the official repos.

- **Includes:** nwg-panel, nwg-drawer, nwg-dock-hyprland, nwg-look, nwg-displays, swaync, gtklock and default configuration files.
- **After install:** The launcher installs the nwg-shell meta package plus Hyprland and the Hyprland dock, then runs `nwg-shell-installer --all` to copy the default configuration into `~/.config`. The packages come from the official repos, so they are stable and easy to update. The shell is keyboard- and accessibility-friendly and works on sway and Hyprland. Log out and back in, or reboot, to see it.
- **Notes:** Official repos; sway and Hyprland.

### prismland — PrismLand
PrismLand: a friendly Niri desktop powered by Dux Shell, with ready presets and gaming packages.

- **Includes:** Niri, Dux Shell (`dux-shell` / `dms`), Niri portals, a PrismLand `niri/config.kdl` and a `prismland-setup` helper.
- **After install:** The launcher installs Niri, Dux Shell and portals, copies the PrismLand config, and installs greetd + tuigreet launching `niri-session`. After the first Niri login, run `prismland-setup` once to generate the DMS fragments and validate the config. The recommended preset is **all-in-one**.
- **Notes:** This is a DWR profile (no separate ISO or package repository yet). Dux Shell provides the bar, launcher, lock screen and OSDs.

### example — Example manifest (demo)
A harmless demo entry used to test the launcher without touching your real desktop.

- **Includes:** A single example configuration file under `~/.config/dwr-demo/`.
- **After install:** Nothing is installed from the repositories. The launcher only copies one small example file so you can verify the install, switch and uninstall flow safely. Use it to try presets, backups and rollback. Remove it afterwards with the normal uninstall option.
- **Notes:** Demo only; installs no packages.

---

## Search

Choose **Search dots** in the main menu, or type a word on the command line:

```bash
./launcher.sh --search quickshell
```

Search works in two layers.

### Local search

Local search always works and needs no network. It looks in `id`, `name`,
`description`, `includes`, `purpose` and `notes`. Several words must all match
(AND). An id or name match ranks above a description or purpose match. Results
use the same aligned table as the dots list:

```
NAME / TYPE / DIFF / READY / PURPOSE / SOURCE
```

Choose a row to continue with the normal, safe install flow. In the dots
selector, press `/` to filter the local list while you type. `Esc` clears the
filter, and `i` still shows the info screen.

### GitHub search

When a word is given, the launcher also asks GitHub for repositories:

- `api.github.com/search/repositories` with `<word> <compositor> dotfiles`,
  sorted by stars, first 15 results. The compositor defaults to `hyprland`;
  pass `--compositor niri` (or use the PrismLand profile) to search Niri dots.
- JSON is read with `jq`, else `python3`. If neither exists, GitHub search
  stops with a clear message and local search still works.
- `curl --get --data-urlencode` builds the query safely.
- If `GITHUB_TOKEN` is set it is used (never written to disk). Without it the
  anonymous rate limit applies.
- Results are cached for 10 minutes in `~/.local/share/dwr/search/`, so the
  rate limit is used less.
- GitHub rows are labelled `external` and `unverified`.

### Installing a GitHub result

The launcher checks the repository with the GitHub contents API for
`install.sh`, `install`, `setup.sh` or `setup`. If it finds one, it writes a
temporary manifest (`type=dots`, `difficulty=hard`, `readiness=manual`,
`install_mode=installer`, `backup_config=yes`) and asks for confirmation before
it runs the installer. `--dry-run` lets you inspect the plan first. If the repo
has no supported installer, nothing is installed and only the repo link is
shown.

---

## Niri and PrismLand

The launcher is compositor-aware. A manifest can set `compositor=niri` (default
is `hyprland`), which changes the essentials, login session and environment:

| | Hyprland | Niri |
|---|---|---|
| Essentials | `hyprpm`, official plugins, `hyprmod` | `niri`, `dux-shell`, Niri portals |
| greetd command | `Hyprland` | `niri-session` |
| GPU env | `AQ_DRM_DEVICES` + iGPU pins | iGPU pins only (no `AQ_DRM_DEVICES`) |
| Plugins & QoL | hyprpm/hyprmod actions | Dux Shell setup + QoL |

**PrismLand** is a ready DWR profile for Niri + Dux Shell:

```bash
./launcher.sh --install prismland --preset all-in-one
```

It installs Niri, Dux Shell and portals, copies a starter
`~/.config/niri/config.kdl`, installs greetd + tuigreet with `niri-session`, and
leaves `prismland-setup` in `~/.local/bin`. After the first Niri login, run:

```bash
prismland-setup
```

This runs `dms setup` (generates the DMS fragments), validates the Niri config
and tells you to restart the shell with `dms restart`. The recommended preset is
**all-in-one**, which also installs the full gaming stack.

Dux Shell provides the bar, launcher, lock screen, OSDs, notifications and
wallpaper handling, replacing waybar/mako/swaylock/wofi-style components. Niri
configs live in `~/.config/niri/config.kdl`.

---

## Plugins & QoL

Open **Plugins & QoL** from the main menu.

### Official Hyprland plugins

- **Build/refresh** installs `hyprpm` (which pulls Hyprland and build tools) and
  builds `borders-plus-plus`, `csgo-vulkan-fix`, `hyprbars`, and `hyprfocus`
  from `hyprwm/hyprland-plugins` using system headers.
- **Enable** requires a running Hyprland session. Pick plugins from a
  multi-select list; the launcher runs `hyprpm enable ...` and `hyprpm reload`.
- Presets other than **Minimal** build these plugins silently in the background;
  the TUI prints nothing about it.
- **Hyprmod** (the GTK4/libadwaita Hyprland settings app) is installed
  automatically in all non-minimal presets, silently. You can also install it
  on demand with **Install Hyprmod** in this menu.

### QoL packages

Install quality-of-life packages after setup from
**Plugins & QoL → Install QoL packages**. Pick a category, then toggle packages
with `Space` and confirm with `Enter`.

| Category | Packages |
|----------|----------|
| Portals & clipboard | `xdg-desktop-portal-hyprland`, `xdg-desktop-portal-gtk`, `wl-clipboard`, `cliphist` |
| Screenshots & recording | `grim`, `slurp`, `hyprshot`, `satty`, `wf-recorder`, `gpu-screen-recorder` |
| Lock, idle & wallpaper | `hyprlock`, `hypridle`, `hyprpaper` |
| Colour & display | `hyprpicker`, `hyprsunset`, `brightnessctl` |
| Audio & media | `playerctl`, `pamixer`, `pavucontrol` |
| System integration | `hyprpolkitagent`, `upower`, `network-manager-applet`, `blueman`, `swayosd` |
| Wayland & utilities | `qt5-wayland`, `qt6-wayland`, `xdg-utils`, `nwg-look` |

Bars, launchers, and notification daemons are intentionally not included because
dots collections usually ship their own.

---

## How it works

```text
launcher.sh
│
├─ lib/detect.sh   → distro, kernel, GPU, AUR helper, bootloader, display manager
├─ lib/dots.sh     → registry, manifests, presets, install/switch/uninstall
├─ lib/search.sh   → local search, GitHub search, search filter
├─ lib/plugins.sh  → Hyprland plugins, Dux/Niri essentials, QoL packages
├─ lib/gpu.sh      → NVIDIA driver, RTD3, env layer, envycontrol
├─ lib/power.sh    → power-profiles-daemon
├─ lib/state.sh    → ownership and state
├─ lib/backup.sh   → backup / rollback
└─ lib/pkg.sh      → pacman / AUR
```

Install flow:

1. Preflight checks (not root, Arch-like, internet, disk space).
2. Dots selection and manifest preview.
3. **Preset selection** and a summary of what will be installed.
4. Full system upgrade and package installation.
5. Ownership-tracked copy of dots files.
6. GPU/power layer application.
7. Summary and a `gpu-doctor` hint.

---

## Switching dots and ownership

When the user wants a different dots collection, choose **Switch dots**:

1. The launcher asks whether to keep or remove packages installed by the old dots.
2. Only files recorded in `owned.paths` are backed up and removed.
3. Nothing outside `owned.paths` is touched, so **your own files are preserved**.
4. The GPU/power layer is re-applied (it survives dots changes).
5. The new dots are selected and installed with a fresh preset.

Ownership is tracked per file, so files you added under `~/.config/hypr` are not
deleted.

> Dots using `install_mode=installer` run their own scripts, so ownership is
> **best-effort**: the launcher diffs `~/.config`, `~/.local/share`, and
> `~/.local/bin` before and after the installer. Backups still allow rollback.

---

## Manifest format

Manifests are never sourced; they are parsed line by line as safe `key=value` pairs.

```ini
id=example
name=Example dots
description=Short description
repo=https://github.com/user/dots
branch=main
install_mode=manifest          # manifest | installer | command
packages=hyprland waybar kitty
aur=some-aur-package
multilib=yes
copy=.config/hypr:hypr .config/waybar:waybar
post=scripts/post.sh
gpu_mode=offload                # offload | nvidia
type=dots                       # dots | shell | meta
difficulty=medium               # easy | medium | hard
purpose=aesthetic,daily         # comma-separated
readiness=ready                 # ready | partial | manual
compositor=hyprland             # hyprland | niri
recommended_preset=all-in-one   # optional hint
includes=Hyprland, Waybar, Kitty, theming
expect=What the installer does and what you should expect afterwards.
notes=Short human-readable note
```

Mode-specific fields:

```ini
# install_mode=installer
installer=install.sh
interpreter=bash
installer_args=install
submodules=yes
needs_aur=yes
backup_config=yes

# install_mode=command
command=caelestia install

# any mode: declare the login manager this dots needs
login_manager=greetd
login_manager_pkgs=greetd greetd-tuigreet
login_manager_cmd=Hyprland
```

| Field | Description |
|-------|-------------|
| `id` | Unique identifier |
| `name` | Display name |
| `repo` | Git URL or local path |
| `branch` | Branch to clone (empty = default) |
| `install_mode` | `manifest`, `installer`, or `command` |
| `packages` | Official repository packages |
| `aur` | AUR packages |
| `multilib` | `yes` to require 32-bit packages |
| `copy` | `repo_path:destination` pairs (space-separated) |
| `post` | Post-install script |
| `gpu_mode` | Suggested GPU mode for the dots |
| `type` | `dots`, `shell`, or `meta` |
| `difficulty` | `easy`, `medium`, or `hard` |
| `purpose` | Comma-separated: `daily`, `gaming`, `developer`, `minimal`, `aesthetic`, `performance`, `productivity`, `media`, `shell`, `accessibility`, `keyboard`, `laptop`, `theming`, `low-resource`, `quickshell`, `material-you`, `beginner`, `wayland` |
| `readiness` | `ready`, `partial`, or `manual` |
| `compositor` | `hyprland` (default) or `niri` |
| `recommended_preset` | Optional preset hint for the UI |
| `includes` | What the dots ships with (bar, launcher, terminal, themes, ...) |
| `expect` | What the installer does and what to expect after the install |
| `notes` | Short human-readable note |
| `installer` | Installer path inside the repo (installer mode) |
| `interpreter` | `bash` or `python3` (installer mode) |
| `installer_args` | Arguments passed to the installer |
| `submodules` | `yes` to clone/update git submodules |
| `needs_aur` | `yes` to make sure an AUR helper exists before an installer |
| `backup_config` | `yes` to back up `~/.config` before an unknown installer/command |
| `login_manager` | Login manager the dots needs (`greetd`); presets skip their own |
| `login_manager_pkgs` | Packages for the login manager (default `greetd greetd-tuigreet`) |
| `login_manager_cmd` | Session command for greetd (default `Hyprland`, or `niri-session` for Niri) |
| `command` | Shell command to run (command mode) |

`copy` destinations are relative to `$HOME`; a leading `/` means an absolute path.

Registry file `dots/index.conf`:

```
id|name|manifest_path_or_URL
```

Try a custom collection:

```bash
./launcher.sh --install https://raw.githubusercontent.com/user/repo/main/custom.manifest
# or a repo URL (installer mode)
./launcher.sh --install https://github.com/user/custom-dots
```

---

## Hybrid GPU

### Offload mode (default)

The desktop renders on the **iGPU**; the NVIDIA GPU wakes only when needed.

- `AQ_DRM_DEVICES=/dev/dri/<iGPU-card>`
- `LIBVA_DRIVER_NAME=iHD` (Intel) / `radeonsi` (AMD)
- Vulkan/EGL pinned to the iGPU (prevents pointless dGPU wakeups)
- Games are offloaded with `game-run`

The environment layer lives in `~/.config/environment.d/90-dwr-gpu.conf`. It is
independent of the dots' `~/.config/hypr` files, so it is **not overwritten** when
you switch dots.

### RTD3 / power management

- `80-nvidia-pm.rules` for PCI runtime PM
- `NVreg_DynamicPowerManagement=0x03` on Ada/Ampere+
- `NVreg_PreserveVideoMemoryAllocations=1` + `nvidia-suspend/resume/hibernate`
- `nvidia-persistenced` is disabled (it blocks RTD3)
- `nvidia-powerd` is enabled (Dynamic Boost)
- `power-profiles-daemon` defaults to `balanced`

### Full GPU modes

```bash
./launcher.sh --gpu nvidia       # NVIDIA only
./launcher.sh --gpu integrated   # iGPU only
./launcher.sh --gpu hybrid       # hybrid
```

These use `envycontrol` (AUR) and require a **reboot**. `optimus-manager` is not
recommended on Wayland.

### Verification

```bash
gpu-doctor
cat /sys/bus/pci/devices/0000:01:00.0/power/runtime_status   # idle: suspended
```

> `nvidia-smi` wakes the GPU, so avoid it for idle power measurements.

---

## Gaming

```bash
game-run %command%          # Steam -> game properties -> launch options
game-run wine game.exe
```

`game-run`:

- Sets `__NV_PRIME_RENDER_OFFLOAD=1`, `__GLX_VENDOR_LIBRARY_NAME=nvidia`,
  `__VK_LAYER_NV_optimus=NVIDIA_only`
- Switches PPD to `performance` during the game and restores the previous profile on exit

The **Gaming** and **All-in-one** presets install the full gaming stack:

- Steam, Lutris, Heroic, Faugus, UMU, Winetricks, Protontricks
- Mangohud, Goverlay, Gamescope, Wine/Proton
- Vulkan (64/32-bit), Mesa 32-bit, OpenAL, GStreamer, mpg123, ALSA/PipeWire
  32-bit libs, GnuTLS, SQLite, OpenCL, libva, GTK3, Liberation fonts
- AUR 32-bit helpers on Arch: `lib32-giflib`, `lib32-openal`,
  `lib32-gst-plugins-base-libs`, `lib32-mpg123`, `lib32-v4l-utils`

CachyOS-native packages are used when available; Arch gets tested fallbacks:

| CachyOS | Arch fallback |
|---------|---------------|
| `heroic-games-launcher-bin` | AUR `heroic-games-launcher-bin` |
| `faugus-launcher` | AUR `faugus-launcher-bin` |
| `wine-cachyos` | `wine-staging` |
| `proton-cachyos-slr` | AUR `proton-ge-custom-bin` |

Multilib is required for Steam and the 32-bit libraries. Gaming packages are
installed system-wide and are not removed when you switch dots.

---

## Backup and rollback

Backups:

```
~/.local/state/dwr/backups/<timestamp>-<label>/
├── home/...
└── root/...
```

```bash
./launcher.sh --rollback              # latest backup
./launcher.sh --rollback=/path/backup # specific backup
```

---

## Directory layout

| Path | Contents |
|------|----------|
| `~/.config/dwr/settings.conf` | Settings |
| `~/.local/state/dwr/state.conf` | Active dots, GPU mode |
| `~/.local/state/dwr/owned.paths` | Owned files |
| `~/.local/state/dwr/owned.pkgs` | Installed packages |
| `~/.local/state/dwr/created.dirs` | Directories created by the launcher |
| `~/.local/state/dwr/logs/` | Install logs |
| `~/.local/state/dwr/backups/` | Backups |
| `~/.local/share/dwr/repos/` | Cloned dots repositories |
| `~/.config/environment.d/90-dwr-gpu.conf` | GPU environment variables |

Project tree:

```
DotsWithRice/
├── launcher.sh
├── lib/{common,ui,detect,pkg,backup,dots,search,state,plugins,gpu,power}.sh
├── dots/{index.conf,manifests/*.manifest}
├── bin/{game-run,gpu-mode,gpu-doctor}
├── assets/{logo.png,social-preview.png,prismland/}
└── tests/{smoke,ownership,search}.sh
```

---

## Troubleshooting

| Symptom | Fix |
|---------|-----|
| `dwr: command not found` | `./launcher.sh --install-tools` |
| dGPU never sleeps | `gpu-doctor`; `lsof +c0 /dev/nvidia*`; ensure `nvidia-persistenced` is off |
| Games run on the iGPU | Set the Steam launch option to `game-run %command%` |
| Black screen in Hyprland | Check `AQ_DRM_DEVICES`; try `--gpu integrated` |
| Niri session missing | Install `niri`/`dux-shell`; check `/usr/share/wayland-sessions/niri.desktop` |
| AUR errors | `paru -Syu`; refresh keyring: `sudo pacman -Sy archlinux-keyring` |
| Package conflicts | `./launcher.sh --rollback`; check `~/.local/state/dwr/logs/` |

Diagnostics:

```bash
./launcher.sh --self-test
./launcher.sh --gpu-doctor
./launcher.sh --dry-run --install example --preset minimal
```

---

## Contributing

- Add new dots manifests under `dots/manifests/`.
- Add a `id|name|manifest` line to the registry.
- Run `./tests/smoke.sh` before submitting changes.
- Prefer verified manifest-based installs over `install_mode=installer`.

---

## License

This project is licensed under the **GNU General Public License v3.0**
(GPL-3.0-or-later).

Copyright (C) 2026 Stegizm

See [LICENSE](LICENSE) for the full text.
