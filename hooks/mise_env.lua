local cmd = require("cmd")
local json = require("json")
local log = require("lib/log")
local expand = require("lib/expand").expand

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

local function load_sops(p)
  local env = {}

  local ageKey = os.getenv("MISE_SOPS_AGE_KEY") or os.getenv("SOPS_AGE_KEY")
  if ageKey then
    env.insert("SOPS_AGE_KEY", ageKey)
  end
  local ageKeyFile = os.getenv("MISE_SOPS_AGE_KEY_FILE") or os.getenv("SOPS_AGE_KEY_FILE")
  if ageKeyFile then
    env.insert("SOPS_AGE_KEY_FILE", ageKeyFile)
  end
  local ok, out = pcall(cmd.exec, ("sops decrypt --output-type json %q"):format(p), {
    env = env,
  })
  if ok then
    if out and #out > 0 then
      return out
    end
  else
    error(out)
  end
end

local function load_as_json(p)
  local jsonOut = load_sops(p)
  if jsonOut == nil then
    if p:match("%.ya?ml$") then
      local ok2, out2 = pcall(cmd.exec, ("yq -o json %q"):format(p))
      if ok2 and out2 and #out2 > 0 then
        jsonOut = out2
      end
    elseif p:match("%.json$") then
      local okr, r = pcall(file.read, p)
      if okr and r and #r > 0 then
        jsonOut = r
      end
    else
      error("Not supported format: " .. p)
    end
  end

  local okj, decoded = pcall(json.decode, jsonOut)
  if okj then
    return decoded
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
    else
      acc[key] = tostring(v)
    end
  end
  return acc
end

function PLUGIN:MiseEnv(ctx)
  log:set_level(ctx.options and ctx.options.log)

  local env_expansion = not (ctx.options and ctx.options.env == false)
  local command_expansion = ctx.options and ctx.options.command == true
  local nested_sep = ctx.options and ctx.options.sep or "_"

  local files = candidates()

  local merged = {}
  for _, f in ipairs(files) do
    local obj = load_as_json(f)
    local kv = flatten_kv(obj, nil, nil, nested_sep)
    for k, v in pairs(kv) do
      merged[k] = expand(v, merged, { cwd = cwd, command = command_expansion, env = env_expansion })
    end
  end

  local out = {}
  for k, v in pairs(merged) do
    table.insert(out, { key = k, value = v })
  end
  return out
end
