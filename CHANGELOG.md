# Changelog

## v0.3.1 — RC

### Fixed
- The version in the banner is right-aligned to the terminal edge again.
- Menus redraw with cursor-up instead of unsupported save/restore sequences,
  fixing repeated "Main menu" headers while navigating.
- TLP/auto-cpufreq are re-enabled on uninstall if the launcher had disabled them
  and the user does not keep the GPU/power settings.

### Changed
- Ownership deduplication now uses in-memory associative sets instead of
  grepping the owned files for every copied file.
- CI explicitly checks that `bin/game-run`, `bin/gpu-doctor`, `bin/gpu-mode`
  and `assets/logo.png` exist.

## v0.3.0 — RC

### Added
- Login manager picker after preset selection: SDDM, greetd + tuigreet, Ly,
  LightDM + GTK greeter, GDM, or None (TTY).
- `--login-manager` flag for non-interactive installs.
- Caelestia now installs greetd + tuigreet automatically (the author's
  recommendation); presets skip their own login manager for that entry.
- `hyprmod` (GTK4 Hyprland settings app) is installed silently in every
  non-minimal preset and can be installed on demand from Plugins & QoL.
- `installer_sha256` manifest field for installer verification.
- File lock to prevent concurrent launcher instances.
- Ownership tracking for root files (udev/modprobe) and safe removal on uninstall.
- GPU diagnostics now lists processes using the NVIDIA device.
- CI workflow, ownership lifecycle test, CONTRIBUTING and issue templates.
- Log rotation (latest 20 logs kept) and commit hash in `--version`.

### Changed
- Removed the unmaintained `hyprdots` (Prasanth) entry.
- UI platform line is now `Arch • Arch-based distros`.
- `greetd-tuigreet` is the correct package name (fixes the v0.2.2 `tuigreet` bug).
- Installers are confirmed before running; custom URLs require explicit consent;
  post-install hooks are confirmed too.
- Manifest evaluation fields are validated before install.
- Dry-run/uninstall reports how many tracked files will be removed.
- Registry parsing trims CRLF from all fields.

### Removed
- `nvidia-smi` calls from detection and modprobe configuration (avoids waking
  the dGPU; uses sysfs/procfs instead).

### Known limitations
- `set -u` is not enabled globally yet (would require a wider audit).
- TUI scrolling/pagination for very small terminals, and anchor-consistent
  multi-select rendering, are still pending.
- No `bats` unit suite yet; CI runs syntax, self-test, smoke and ownership tests.
- No AUR PKGBUILD yet.