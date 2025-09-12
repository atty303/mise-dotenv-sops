local cmd = require("cmd")
local json = require("json")
local expand = require("expand").expand

local is_log = os.getenv("MISE_TOOL_OPTS__LOG") and true or false
local function log(message)
  if is_log then
    io.stderr:write("[sops-dotenv] " .. message .. "\n")
  end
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
      log(p .. ": found")
      table.insert(xs, p)
    else
      log(p .. ": missing")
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

local function load_as_json(p)
  local ok, out = pcall(cmd.exec, ("sops decrypt --output-type json %q"):format(p))
  if ok and out and #out > 0 then
    local okj, decoded = pcall(json.decode, out)
    if okj then
      return decoded
    end
  end

  if p:match("%.ya?ml$") then
    local ok2, out2 = pcall(cmd.exec, ("yq -o json %q"):format(p))
    if ok2 and out2 and #out2 > 0 then
      local okj2, decoded2 = pcall(json.decode, out2)
      if okj2 then
        return decoded2
      end
    end
    return {}
  else
    local raw
    if file.read then
      local okr, r = pcall(file.read, p)
      if okr then
        raw = r
      end
    end
    if not raw then
      local okc, cat = pcall(cmd.exec, ("cat %q"):format(p))
      if okc then
        raw = cat
      end
    end
    if raw and #raw > 0 then
      local okj3, decoded3 = pcall(json.decode, raw)
      if okj3 then
        return decoded3
      end
    end
    return {}
  end
end

local function flatten_kv(obj, prefix, acc, sep)
  acc = acc or {}
  sep = sep or (os.getenv("MISE_TOOL_OPTS__SEP") or "__")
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

function PLUGIN:BackendExecEnv(ctx)
  if ctx.tool ~= "activate" then
    return {}
  end

  local files = candidates()
  if is_log then
    log("Loading environment from files: " .. json.encode(files))
  end

  local merged = {}
  for _, f in ipairs(files) do
    local obj = load_as_json(f)
    local kv = flatten_kv(obj)
    for k, v in pairs(kv) do
      merged[k] = expand(v, merged, { cwd = cwd })
    end
  end

  local out = { env_vars = {} }
  for k, v in pairs(merged) do
    table.insert(out.env_vars, { key = k, value = v })
  end
  return out
end
