-- based on https://github.com/kayibea/dotenv/blob/7e15b8f1eca40ff795164243c5f4b21fb033a2d3/dotenv.lua

local M = {}

--@param data string
--@return table<string, string>
function M.parse(data)
  local env = {}

  for line in data:gmatch("[^\r?\n]+") do
    if not line:match("^%s*[#;]") and not line:match("^%s*$") then
      local key, value = line:match("^%s*([^=]+)%s*=%s*(.-)%s*$")
      if key and value then
        key = key:gsub("^%s+", ""):gsub("%s+$", "")
        value = value:gsub('^"(.*)"$', "%1"):gsub("^'(.*)'$", "%1")
        value = value:gsub("\\n", "\n"):gsub("\\r", "\r"):gsub("\\t", "\t")
        value = value:gsub("\\\\", "\\")
        value = value:gsub('\\"', '"'):gsub("\\'", "'")
        env[key] = value
      end
    end
  end

  return env
end

return M
