# mise=dotenv-sops (mise backend plugin)

Load environment variables from `.env*.{yaml,json}` on **`activate`** using *
*SOPS** (with fallbacks) and expand shell-like variables in values.

- Files supported: `.env.yaml`, `.env.json`, `.env.local.yaml`,
  `.env.local.json`, `.env.<ENV>.yaml`, `.env.<ENV>.json`,
  `.env.<ENV>.local.yaml`, `.env.<ENV>.local.json`
- `MISE_ENV` can be a comma-separated **string array** (e.g.
  `developer,stage-prod`). All existing files are loaded and **later files win
  **.
- Values are expanded:
  - `$NAME` / `${NAME}` variable expansion
  - `$(command)` command substitution
  - `\$` escapes a literal `$`

## Why a backend plugin?

Backend plugins let you inject env-vars for pseudo-tools (like
`dotenv-sops:activate`) without managing real binaries. The plugin only returns
`env_vars` from `BackendExecEnv` when `ctx.tool == "activate"`.

## Install

```bash
# Link locally for development
mise plugins link dotenv-sops /path/to/dotenv-sops

# In your project
echo 'tools = ["dotenv-sops:activate@system"]' >> .mise.toml
# or add to the existing [tools] table accordingly
```
