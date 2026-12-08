<div align="center">

<img src="assets/logo.png" alt="DWR Launcher logo" width="160">

# DWR Launcher

**DotsWithRice Launcher** — a terminal-based Hyprland dots installer and hybrid GPU helper.

Built for **Arch Linux and Arch-based** systems that start without a desktop environment.

![status](https://img.shields.io/badge/status-alpha-orange)
![version](https://img.shields.io/badge/version-0.1.4-blue)
![platform](https://img.shields.io/badge/platform-Arch%20%7C%20CachyOS%20%7C%20EndeavourOS-blue)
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
- [Bundled dots collections](#bundled-dots-collections)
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

> Early-stage (alpha). Curated dots currently use their upstream installers;
> the manifest-based installer is the extensible path for verified collections.

---

## Features

- **Pure Bash + ANSI UI** — no `gum`, `whiptail`, or `fzf` dependency.
- **Install / switch / uninstall** — full lifecycle from one menu.
- **Preset-driven installs** — Minimal, Daily driver, Gaming, Developer, All-in-one, or Custom.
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
| Arch or `ID_LIKE=arch` | CachyOS, EndeavourOS, Arco, etc. |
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
GPU / power settings - offload, full mode, diagnostics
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
| `./launcher.sh --install <id\|ref>` | Install dots (id, manifest path, or URL) |
| `./launcher.sh --install end4 --preset gaming` | Install with a preset, non-interactively |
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
| **Minimal** | Dots only. No extra packages. |
| **Daily driver** | Base desktop stack (PipeWire, NetworkManager, Bluetooth, portals, fonts, Kitty) and a login manager (SDDM) if none is present. |
| **Gaming** | Daily driver + `gamemode`, `mangohud`, `gamescope` and 32-bit variants. |
| **Developer** | Daily driver + `base-devel`, `git`, `neovim`, `tmux`, `ripgrep`, `fd`, `fzf`, `jq`. |
| **All-in-one** | Daily driver + gaming tools + developer tools + login manager if needed. |
| **Custom** | Prompts individually for each optional component. |

Example:

```bash
./launcher.sh --install end4 --preset gaming
./launcher.sh --install end4 --preset all-in-one
./launcher.sh --install end4 --preset minimal --dry-run
```

The GPU mode is chosen separately (GPU/power menu or `--gpu`). A manifest can
suggest a default with `gpu_mode=offload|nvidia`.

---

## Bundled dots collections

Run `./launcher.sh --list` for the current registry and evaluation columns, or
`./launcher.sh --info <id>` for a single entry.

| ID | Collection | Type | Difficulty | Purpose | Ready |
|----|------------|------|------------|---------|-------|
| `end4` | end-4 dots-hyprland | dots | medium | aesthetic, daily, quickshell | ready |
| `hyprdots` | Hyprdots (Prasanth) | dots | medium | aesthetic, minimal, theming | ready |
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
| `colorshell` | Colorshell | shell | medium | shell, theming, aesthetic | partial |
| `nwg-shell` | nwg-shell | meta | easy | daily, accessibility, productivity | ready |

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

---

## How it works

```text
launcher.sh
│
├─ lib/detect.sh   → distro, kernel, GPU, AUR helper, bootloader, display manager
├─ lib/dots.sh     → registry, manifests, presets, install/switch/uninstall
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
notes=Short human-readable note
```

Mode-specific fields:

```ini
# install_mode=installer
installer=install.sh
interpreter=bash
installer_args=install
submodules=yes
backup_config=yes

# install_mode=command
command=caelestia install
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
| `notes` | Short human-readable note |
| `installer` | Installer path inside the repo (installer mode) |
| `interpreter` | `bash` or `python3` (installer mode) |
| `installer_args` | Arguments passed to the installer |
| `submodules` | `yes` to clone/update git submodules |
| `backup_config` | `yes` to back up `~/.config` before an unknown installer/command |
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

Optional (chosen by the Gaming preset): `gamemode`, `mangohud`, `gamescope`, and
32-bit variants.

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
├── lib/{common,ui,detect,pkg,backup,dots,state,gpu,power}.sh
├── dots/{index.conf,manifests/*.manifest}
├── bin/{game-run,gpu-mode,gpu-doctor}
├── assets/
└── tests/smoke.sh
```

---

## Troubleshooting

| Symptom | Fix |
|---------|-----|
| `dwr: command not found` | `./launcher.sh --install-tools` |
| dGPU never sleeps | `gpu-doctor`; `lsof +c0 /dev/nvidia*`; ensure `nvidia-persistenced` is off |
| Games run on the iGPU | Set the Steam launch option to `game-run %command%` |
| Black screen in Hyprland | Check `AQ_DRM_DEVICES`; try `--gpu integrated` |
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
