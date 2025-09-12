local cmd = require("cmd")
local json = require("json")
local tinyyaml = require("vendor/lua-tinyyaml/tinyyaml")
local log = require("lib/log")
local expand = require("lib/expand").expand

local function is_windows()
  return package.config:sub(1, 1) == "\\"
end

local function file_read(path)
  local f = io.open(path, "r")
  if not f then
    return
  end
  local raw = f:read("*all")
  f:close()
  return raw
end

local function exists(p)
  local f = io.open(p, "r")
  if f ~= nil then
    io.close(f)
    return true
  else
    return false
  end
end

local function split_csv(s)
  local t = {}
  if not s or s == "" then
    return t
  end
  for part in s:gmatch("[^,%s]+") do
    table.insert(t, part)
  end
  return t
end

local function candidates()
  local xs = {}
  local function push(p)
    if exists(p) then
      log:info(p .. ": found")
      table.insert(xs, p)
    else
      log:debug(p .. ": missing")
    end
  end

  push(".env.yaml")
  push(".env.json")
  push(".env.local.yaml")
  push(".env.local.json")

  local envs = split_csv(os.getenv("MISE_ENV"))
  for _, e in ipairs(envs) do
    push(".env." .. e .. ".yaml")
    push(".env." .. e .. ".json")
    push(".env." .. e .. ".local.yaml")
    push(".env." .. e .. ".local.json")
  end

  return xs
end

local function load_error(message, strict)
  if strict then
    error(message)
  else
    log:error(message)
  end
end

local function load_sops(p, strict)
  local envs = {}

  local ageKey = os.getenv("MISE_SOPS_AGE_KEY") or os.getenv("SOPS_AGE_KEY")
  if ageKey then
    envs.SOPS_AGE_KEY = ageKey
    log:debug("SOPS_AGE_KEY found: " .. "<redacted>")
  end
  local ageKeyFile = os.getenv("MISE_SOPS_AGE_KEY_FILE") or os.getenv("SOPS_AGE_KEY_FILE")
  if ageKeyFile then
    envs.SOPS_AGE_KEY_FILE = ageKeyFile
    log:debug("SOPS_AGE_KEY_FILE found: " .. ageKeyFile)
  end
  local sops_command = is_windows() and ("sops decrypt --output-type json %s"):format(p)
    or ("sops decrypt --output-type json %q"):format(p)
  log:debug("$ " .. sops_command)
  local ok, out = pcall(cmd.exec, sops_command, {
    env = envs,
  })
  if ok and out and #out > 0 then
    return out
  else
    load_error(out, strict)
  end
end

local function decode_yaml(p, raw, strict, yq)
  if not yq then
    local out = tinyyaml.parse(raw)
    log:debug("dotenv-sops: YAML decoded with lua-tinyyaml: " .. type(out))
    log:debug(out)
    if out ~= nil then
      return out
    else
      log:warning("dotenv-sops: Failed to decode YAML with lua-tinyyaml, fallback to yq: " .. p)
    end
  end

  local yq_command = is_windows() and ("yq eval -o json %s"):format(p) or ("yq eval -o json %q"):format(p)
  log:debug("$ " .. yq_command)
  local ok, out = pcall(cmd.exec, yq_command)
  if ok and out and #out > 0 then
    log:debug("dotenv-sops: YAML decoded with yq: " .. type(out))
    log:debug(out)
    local ok2, decoded = pcall(json.decode, out)
    if ok2 and decoded ~= nil then
      return decoded
    else
      load_error("dotenv-sops: Failed decode JSON parsed from YAML with yq: " .. out, strict)
    end
  else
    load_error("dotenv-sops: Failed decode YAML with yq: " .. p, strict)
    return
  end
end

local function load_as_json(p, strict, yq)
  local format
  if string.lower(p):match("%.ya?ml$") then
    format = "yaml"
  elseif string.lower(p):match("%.json$") then
    format = "json"
  else
    load_error("dotenv-sops: Not supported format: " .. p, strict)
    return
  end
  log:debug("format=" .. format)

  -- Read dotenv file
  local raw = file_read(p)
  if raw == nil then
    load_error("dotenv-sops: Failed to read: " .. p, strict)
    return
  end

  -- parse to table
  local decodedRaw
  if format == "yaml" then
    decodedRaw = decode_yaml(p, raw, strict, yq)
    if decodedRaw == nil then
      return
    end
  else
    local ok, decoded = pcall(json.decode, raw)
    if ok then
      decodedRaw = decoded
    else
      load_error("dotenv-pass: Failed to decode json: " .. p, strict)
      return
    end
  end

  -- Detect sops metadata
  local hasSopsMetadata = false
  if format == "json" or format == "yaml" then
    hasSopsMetadata = type(decodedRaw.sops) == "table"
  else
    assert(false, "Unreachable")
  end
  log:debug("sops metadata=" .. tostring(hasSopsMetadata))

  if hasSopsMetadata then
    local sopsJson = load_sops(p, strict)
    if sopsJson == nil then
      return
    end
    return json.decode(sopsJson)
  else
    return decodedRaw
  end
end

local function flatten_kv(obj, prefix, acc, sep)
  acc = acc or {}
  if type(obj) ~= "table" then
    return acc
  end
  for k, v in pairs(obj) do
    local key = prefix and (prefix .. sep .. k) or k
    if type(v) == "table" then
      flatten_kv(v, key, acc, sep)
    elseif type(v) == "userdata" then
      log:debug(k .. ": " .. type(v))
    else
      acc[key] = tostring(v)
    end
  end
  return acc
end

function PLUGIN:MiseEnv(ctx)
  log:set_level(ctx.options and ctx.options.log)

  local env_subst = not (ctx.options and ctx.options.env == false)
  local command_subst = ctx.options and ctx.options.command == true
  local nested_sep = ctx.options and ctx.options.sep or "_"
  local strict = not (ctx.options and ctx.options.strict == false)
  local yq = ctx.options and ctx.options.yq == true
  log:debug(
    "options: { env="
      .. tostring(env_subst)
      .. ", command="
      .. tostring(command_subst)
      .. ', sep="'
      .. nested_sep
      .. '", strict='
      .. tostring(strict)
      .. '", yq='
      .. tostring(yq)
      .. " }"
  )

  local files = candidates()

  local merged = {}
  for _, f in ipairs(files) do
    local obj = load_as_json(f, strict, yq)
    local kv = flatten_kv(obj, nil, nil, nested_sep)
    for k, v in pairs(kv) do
      if v ~= nil then
        merged[k] = expand(v, merged, { cwd = cwd, command = command_subst, env = env_subst })
      end
    end
  end

  local out = {}
  for k, v in pairs(merged) do
    table.insert(out, { key = k, value = v })
  end
  return out
end
