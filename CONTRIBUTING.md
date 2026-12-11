# Contributing

Thanks for helping improve DWR Launcher.

## Adding a dots collection

1. Add a manifest under `dots/manifests/<id>.manifest`.
2. Register it in `dots/index.conf` as `id|name|manifest_path`.
3. Fill in at least:
   - `id`, `name`, `description`, `repo`, `branch`
   - `install_mode` (`manifest`, `installer`, or `command`)
   - `type`, `difficulty`, `purpose`, `readiness`, `includes`, `expect`, `notes`
4. Prefer `install_mode=installer` only for upstream scripts you have reviewed.
5. Run `./launcher.sh --self-test` before opening a PR.

## Testing

```bash
./tests/smoke.sh
./tests/ownership.sh
```

CI also runs syntax checks and `shellcheck -S error`.

## Style

- Bash 5.x, no external TUI dependencies.
- Keep user-facing text in English.
- Do not add comments unless they explain something non-obvious.
- Never commit secrets, tokens, or machine-specific state.