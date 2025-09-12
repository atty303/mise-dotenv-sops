-- expand.lua
-- Support for variable expansion of $NAME / ${NAME}, command substitution $(command), and \$ escape
local cmd = require("cmd")

local function getenv(name, envtbl)
  if envtbl and envtbl[name] ~= nil then
    return tostring(envtbl[name])
  end
  return os.getenv(name) or ""
end

local function expand(input, envtbl, options)
  if input == nil then
    return
  end

  options = options or {}
  local ESC = "\1DOLLAR_ESC\2"
  local s = tostring(input):gsub("\\%$", ESC)

  -- ${NAME}, $NAME
  if not (options.env == false) then
    s = s:gsub("%${([A-Za-z_][A-Za-z0-9_]*)}", function(n)
      return getenv(n, envtbl)
    end)
    s = s:gsub("%$([A-Za-z_][A-Za-z0-9_]*)", function(n)
      return getenv(n, envtbl)
    end)
  end

  -- $(command)
  s = s:gsub("%$%b()", function(m)
    if options.command == false then
      return m
    end
    local inner = m:match("^%$%((.*)%)$") or ""
    inner = inner:gsub("\\%$", ESC)
    if not (options.env == false) then
      inner = inner:gsub("%${([A-Za-z_][A-Za-z0-9_]*)}", function(n)
        return getenv(n, envtbl)
      end)
      inner = inner:gsub("%$([A-Za-z_][A-Za-z0-9_]*)", function(n)
        return getenv(n, envtbl)
      end)
    end
    local ok, out = pcall(cmd.exec, inner, options or {})
    out = (ok and out or ""):gsub("%s*$", "")
    return out
  end)

  return s:gsub(ESC, "$")
end

return { expand = expand }
