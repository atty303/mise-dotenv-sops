# mise-dotenv-sops complete example

This is a complete example usage of mise-dotenv-sops.

## Install

```bash
mise plugin install dotenv-sops
```

## Usage

```bash
MISE_ENV=ci,sops MISE_SOPS_AGE_KEY_FILE=keys.txt mise env --dotenv
```

Outputs:

```dotenv
[sops-dotenv INFO] .env.yaml: found
[sops-dotenv INFO] .env.json: found
[sops-dotenv INFO] .env.local.yaml: found
[sops-dotenv INFO] .env.ci.yaml: found
[sops-dotenv INFO] .env.sops.yaml: found
CI_VAR=This value is only set then `MISE_ENV=ci` is set
CLEARTEXT=This value is not encrypted (SOPS's partial encryption feature)
ENCRYPTED_enc=This value is encrypted
JSON_DATE=Fri Sep 12 17:30:19 JST 2025
JSON_PORT=8080
JSON_URL=http://localhost:8080
JSON_VAR=This is loaded from .env.json
OVERRIDE_VAR=You can override var defined at .env.yaml! And can subsitute YAML_VAR: This is loaded from .env.yaml
YAML_DATE=Fri Sep 12 17:30:19 JST 2025
YAML_PORT=3000
YAML_URL=http://localhost:3000
YAML_VAR=This is loaded from .env.yaml
```
