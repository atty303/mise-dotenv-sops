local function dump(o)
  if type(o) == "table" then
    local s = "{ "
    for k, v in pairs(o) do
      if type(k) ~= "number" then
        k = '"' .. k .. '"'
      end
      s = s .. "[" .. k .. "] = " .. dump(v) .. ","
    end
    return s .. "} "
  else
    return tostring(o)
  end
end

local M = {}

M.level = 4

function M:set_level(level_name)
  local levels = {
    debug = 0,
    info = 1,
    warning = 2,
    error = 3,
    off = 4,
  }
  self.level = levels[level_name] or 4
end

local colors = {
  reset = "\27[0m",
  debug = "\27[90m",
  info = "\27[36m",
  warn = "\27[33m",
  error = "\27[31m",
}

function M:debug(message)
  if self.level == 0 then
    io.stderr:write(colors["debug"] .. "[sops-dotenv DEBUG] " .. dump(message) .. colors["reset"] .. "\n")
  end
end

function M:info(message)
  if self.level <= 1 then
    io.stderr:write(colors["info"] .. "[sops-dotenv INFO] " .. dump(message) .. colors["reset"] .. "\n")
  end
end

function M:warning(message)
  if self.level <= 2 then
    io.stderr:write(colors["warn"] .. "[sops-dotenv WARNING] " .. dump(message) .. colors["reset"] .. "\n")
  end
end

function M:error(message)
  if self.level <= 3 then
    io.stderr:write(colors["error"] .. "[sops-dotenv ERROR] " .. dump(message) .. colors["reset"] .. "\n")
  end
end

return M
