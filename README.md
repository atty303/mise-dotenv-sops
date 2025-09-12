# mise-dotenv-sops (mise backend plugin)

Load environment variables from `.env*.{yaml,json}` in the project root and
inject them during the mise activate phase. If needed, decrypt with SOPS and
support shell-like expansions in values: `$VAR` and `$(command)`.

## Usage

### Overview

- Supported files (read existing ones in this order and merge; later wins)
  - `.env.yaml`, `.env.json`
  - `.env.local.yaml`, `.env.local.json`
  - `.env.<ENV>.yaml`, `.env.<ENV>.json`
  - `.env.<ENV>.local.yaml`, `.env.<ENV>.local.json`
- ENV set by `MISE_ENV` (comma-separated allowed, e.g. `stg,prod`). Files are
  loaded in that order; later values override earlier ones.
- Value expansion
  - Variable: `$NAME` / `${NAME}` (undefined becomes empty)
  - Command substitution: `$(command)` (disabled by default)
  - Escape: `\$` means a literal `$`
- Nested keys are flattened with a separator (default `_`).
  - Example: `{ db: { host: "localhost" } }` → `db_host=localhost`

### Requirements

- mise
- yq (for YAML → JSON conversion)
- sops (only when decrypting encrypted .env files)

### Install (per project)

1. Add the plugin in your `mise.toml`

    ```toml
    ```

2. Set SOPS keys if needed
  - Via environment variables
    - `MISE_SOPS_AGE_KEY` or `SOPS_AGE_KEY` (key text)
    - `MISE_SOPS_AGE_KEY_FILE` or `SOPS_AGE_KEY_FILE` (path to a key file)

3. Load env

  - mise loads automatically during activation. To inspect manually:
    - `mise env` to see the current effective environment

### Configuration (optional)

You can toggle behavior in the `[env]` section of `.mise.toml`.

Defaults:

```toml
[env._.dotenv-sops]
log = "off"
command = false
env = true
sep = "_"
strict = true
```

- log: `debug` | `info` | `warn` | `error` | `off`
- command: enable `$(...)` command substitution when `true` (default: false)
- env: disable `$VAR` expansion when `false` (default: true)
- sep: separator for flattening nested keys (default: `_`)
- strict: when `false`, continue on load errors and only log (default: true =
  stop on failure)

Tips

- `MISE_ENV` accepts an ordered, comma-separated list (e.g.
  `MISE_ENV=stg,prod`). Only existing files are loaded; the last one wins.
- If YAML/JSON contains SOPS metadata (yaml: `sops:`, json: `"sops":`),
  decryption is attempted automatically. Without it, YAML is converted to JSON
  with yq; JSON is read as-is.

### FAQ

- Files not found or nothing loaded
  - Only the project root is scanned. Check file names and extensions like
    `.env.yaml`.
- Can I reference outer environment variables in expansions?
  - Yes. Also, later values in the same file can reference earlier ones.
- Is command substitution risky?
  - It is disabled by default.
- `mise env --env NAME` doesn't load variables from `.env.NAME.yaml`
  - `--env` global option only affects `mise.toml` loading, it doesn't affect
    plugins. Use `MISE_ENV=NAME mise env`.

## Development

### Local development

You can link the plugin locally:

```bash
mise plugin link dotenv-sops . --force
```

### Tests

Run `mise run test`.

How it works:
- Compares `mise env -J` output with each case's `expected.yaml`.
- SOPS keys are set temporarily according to `expected.yaml` using
  `MISE_SOPS_AGE_KEY` / `MISE_SOPS_AGE_KEY_FILE`.
