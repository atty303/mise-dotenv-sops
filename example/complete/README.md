# mise-dotenv-sops complete example

This is a complete example usage of mise-dotenv-sops.

## Install

```bash
mise plugin install dotenv-sops
```

## Usage

```dotenv
# MISE_ENV=ci mise env --dotenv
[sops-dotenv INFO] .env.yaml: found
[sops-dotenv INFO] .env.json: found
[sops-dotenv INFO] .env.local.yaml: found
JSON_DATE=$(date)
JSON_PORT=8080
JSON_URL=http://localhost:8080
JSON_VAR=This is loaded from .env.json
OVERRIDE_VAR=You can override var defined at .env.yaml! And can subsitute YAML_VAR: This is loaded from .env.yaml
YAML_DATE=$(date)
YAML_PORT=3000
YAML_URL=http://localhost:3000
YAML_VAR=This is loaded from .env.yaml
```
