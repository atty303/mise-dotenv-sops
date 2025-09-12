# mise-dotenv-sops

This plugin adds dotenv-like functionality to Mise.

Load environment variables from `.env.{yaml,json}` in the `mise.toml`.
If needed, decrypt with SOPS and
support shell-like expansions in values: `$VAR` and `$(command)`.

## Features

- YAML/JSON files can be loaded.
- Mise environment set by `MISE_ENV` (comma-separated allowed, e.g. `stg,prod`)
  is supported.
- Environment variables can be expanded.
- Command substitution is supported.
- Nested keys are flattened with a separator.
- SOPS is supported.

## Requirements

- mise
- yq (for YAML → JSON conversion)
- sops (only when decrypting encrypted .env files)

## Install (per project)

1. Configure your `mise.toml` using [example/complete](./example/complete) as a
   reference.
2. Install the plugin: `mise plugin install dotenv-sops`
3. If needed, set SOPS keys via environment variables:

   - `MISE_SOPS_AGE_KEY` or `SOPS_AGE_KEY`: Age private key used for SOPS secret
     decryption.
   - `MISE_SOPS_AGE_KEY_FILE` or `SOPS_AGE_KEY_FILE`: Path to the Age private key
     file used for SOPS secret decryption.

4. Mise loads automatically during activation. To inspect manually `mise env` to
   see the current effective environment

## Configuration (optional)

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
- strict: when `false`, continues on load errors and only logs them (default:
  true = stop on failure)

Tips

- `MISE_ENV` accepts an ordered, comma-separated list (e.g.
  `MISE_ENV=stg,prod`). Only existing files are loaded; the last one wins.
- If YAML/JSON contains SOPS metadata (yaml: `sops:`, json: `"sops":`),
  decryption is attempted automatically. Without it, YAML is converted to JSON
  with yq; JSON is read as-is.

## FAQ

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

## File loading order

`MISE_ENV=ENV1,ENV2` reads existing files in this order and merges them; later
entries win.

- `.env.yaml`, `.env.json`
- `.env.local.yaml`, `.env.local.json`
- `.env.<ENV1>.yaml`, `.env.<ENV1>.json`
- `.env.<ENV1>.local.yaml`, `.env.<ENV1>.local.json`
- `.env.<ENV2>.yaml`, `.env.<ENV2>.json`
- `.env.<ENV2>.local.yaml`, `.env.<ENV2>.local.json`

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

## Motivation

```toml
[env]
_.file = ["{{cwd}}/.env", "{{cwd}}/.env.yaml", "{{cwd}}/.env.local.yaml"]
```

By placing the above setting at the top level, you can simulate dotenv loading
with Mise’s built-in features, but some capabilities were missing.

- Variable substitution is not performed when reading YAML or JSON.
- Only the dotenv format processed by dotenvy performs variable substitution.

The built-in SOPS integration only supports JSON, YAML, or TOML files.
In other words, Mise does not support variable substitution for encrypted files.

This plugin focuses on enabling variable substitution in YAML, where SOPS
supports partial encryption via comments.

## TODO

- [ ] Import another dotenv file from dotenv files
- [ ] Use cache for speed optimization
- [ ] Support TOML, INI, dotenv formats
