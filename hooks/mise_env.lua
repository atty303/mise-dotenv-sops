local cmd = require("cmd")
local json = require("json")
local log = require("lib/log")
local utils = require("lib/utils")
local expand = require("lib/expand").expand
local parse_yaml = require("lib/parse/yaml").parse
local parse_json = require("lib/parse/json").parse
local parse_dotenv = require("lib/parse/dotenv").parse

local FORMAT = {
  yaml = "yaml",
  json = "json",
  dotenv = "dotenv",
}

local function detect_format(filename)
  local f = string.lower(filename)
  if f:match("%.ya?ml$") then
    return FORMAT.yaml
  elseif f:match("%.json$") then
    return FORMAT.json
  elseif f:match("%.toml$") then
    error("Unsupported file format: toml")
  elseif f:match("%.ini$") then
    error("Unsupported file format: ini")
  end
  return FORMAT.dotenv
end

local function decrypt_sops(filename)
  local envs = {}

  local age_key = os.getenv("MISE_SOPS_AGE_KEY") or os.getenv("SOPS_AGE_KEY")
  if age_key then
    envs.SOPS_AGE_KEY = age_key
    log:debug("SOPS_AGE_KEY: " .. "<redacted>")
  end

  local age_key_file = os.getenv("MISE_SOPS_AGE_KEY_FILE") or os.getenv("SOPS_AGE_KEY_FILE")
  if age_key_file then
    envs.SOPS_AGE_KEY_FILE = age_key_file
    log:debug("SOPS_AGE_KEY_FILE: " .. age_key_file)
  end

  local repl = utils.is_windows() and "%s" or "%q"
  local command = ("sops decrypt --output-type json " .. repl):format(filename)
  log:debug("executing " .. command)
  local out = cmd.exec(command, { env = envs })
  -- workaround for sops on windows
  if utils.is_windows() then
    out = out:gsub("\r\n", "\n")
  end
  return out
end

local function load_dotenv(filename, options)
  local format = detect_format(filename)
  log:debug("detected format: " .. format)

  -- read env file
  local raw_data = utils.file_read(filename)

  -- parse to table (encrypted)
  local raw_table
  local sops_metadata = false
  if format == FORMAT.yaml then
    raw_table = parse_yaml(filename, raw_data, options)
    sops_metadata = type(raw_table.sops) == "table"
  elseif format == FORMAT.json then
    raw_table = parse_json(raw_data)
    sops_metadata = type(raw_table.sops) == "table"
  elseif format == FORMAT.dotenv then
    raw_table = parse_dotenv(raw_data)
    sops_metadata = string.match(raw_data, "\nsops_version=") ~= nil
  else
    error("Unsupported file format: " .. format)
  end
  log:debug("raw_table: " .. utils.dump(raw_table))

  if sops_metadata then
    local sops_json = decrypt_sops(filename)
    return parse_json(sops_json)
  else
    return raw_table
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

local function candidates()
  local xs = {}
  local missing = {}
  local function push(p)
    if utils.file_exists(p) then
      table.insert(xs, p)
    else
      table.insert(missing, p)
    end
  end

  function push_ext(p)
    push(p)
    push(p .. ".json")
    push(p .. ".yaml")
  end

  push_ext(".env")
  push_ext(".env.local")

  local envs = utils.split_csv(os.getenv("MISE_ENV"))
  for _, e in ipairs(envs) do
    push_ext(".env." .. e)
    push_ext(".env." .. e .. ".local")
  end

  return { found = xs, missing = missing }
end

function PLUGIN:MiseEnv(ctx)
  local co = ctx.options or {}
  local options = {
    log = (co.log or "off"),
    env = not (co.env == false),
    command = (co.command == true),
    sep = (co.sep or "_"),
    strict = (co.strict == false),
    yq = (co.yq == true),
  }

  log:set_level(options.log)
  log:debug(utils.dump(options))

  local c = candidates()
  log:info("discovered .env: " .. json.encode(c.found))
  log:debug("missing .env: " .. json.encode(c.missing))

  local merged = {}
  for _, f in ipairs(c.found) do
    log:debug("loading " .. f)
    local obj = utils.try(function()
      return load_dotenv(f, options)
    end, function(e)
      if options.strict then
        error("[dotenv-sops] " .. utils.dump(e))
      else
        log:error(e)
      end
    end)
    if obj == nil then
      log:warning(f .. ": ignore (strict=false)")
    end

    local kv = flatten_kv(obj, nil, nil, options.sep)
    for k, v in pairs(kv) do
      if v ~= nil then
        merged[k] = expand(v, merged, { cwd = cwd, command = options.command, env = options.env })
      end
    end
  end

  local out = {}
  for k, v in pairs(merged) do
    table.insert(out, { key = k, value = v })
  end
  return out
end
