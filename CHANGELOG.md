# Changelog

## v0.3.3 — RC

### Added
- Niri support through a compositor abstraction (`compositor=hyprland|niri`).
- Niri + Dux Shell essentials (`niri`, `dux-shell`, Niri portals) instead of
  hyprpm/hyprmod for Niri dots.
- `niri-session` login support for greetd and compositor-aware login manager
  handling.
- PrismLand DWR profile: Niri + Dux Shell + starter config + `prismland-setup`
  helper, with greetd + tuigreet and the all-in-one preset recommendation.
- Full gaming stack in the Gaming and All-in-one presets, with CachyOS-native
  packages and Arch/AUR fallbacks.
- `--compositor niri` and compositor-aware GitHub search queries.

### Changed
- GPU environment for Niri omits Hyprland-only `AQ_DRM_DEVICES`.
- Hyprland-only QoL packages are hidden from the Niri QoL menu.
- Plugins & QoL offers Dux Shell setup on Niri.

## v0.3.2 — RC

### Added
- Dots search: `lib/search.sh` with `search_local`, `search_github`,
  `search_menu` and `search_filter`.
- Local search over id, name, description, includes, purpose and notes. Multiple
  words are ANDed; id/name matches rank above description/purpose matches.
  Text matching runs with `LC_ALL=C`.
- Live GitHub search through `api.github.com/search/repositories`
  (`<words> hyprland dotfiles`, top 15 by stars). Uses `jq` or `python3` for
  JSON; without either, GitHub search stops with a clear error and local search
  keeps working.
- GitHub queries use `curl --get --data-urlencode`. `GITHUB_TOKEN` is used when
  set (never written to disk); otherwise the anonymous rate limit applies.
- GitHub results are cached for 10 minutes in `$DATA_DIR/search/` to reduce rate
  limit use.
- Install from a GitHub result: the contents API looks for
  `install.sh` / `install` / `setup.sh` / `setup`. Found installers get a
  temporary manifest (`type=dots`, `difficulty=hard`, `readiness=manual`,
  `install_mode=installer`, `backup_config=yes`,
  `notes=External GitHub result; unverified`). A clear warning and confirmation
  come first, and `--dry-run` is suggested. No installer means no install.
- **Search dots** entry in the main menu and `./launcher.sh --search <word>` on
  the command line.
- `/` opens a local filter in the dots selector; `Esc` clears it and `i` still
  shows info.
- Temporary manifests are written under `$DATA_DIR/tmp/`.

### Changed
- Table drawing moved out of `dots_choose` into shared helpers
  (`dots_table_header`, `dots_table_row`, `dots_table_plain_row`). Search
  results use the same layout, with NAME / TYPE / DIFF / READY / PURPOSE /
  SOURCE columns.
- GitHub results are labelled `external` and `unverified`.

### Tests
- `tests/search.sh`: local search, AND matching, filter, and GitHub JSON parsing
  from a fixture (no live API call).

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