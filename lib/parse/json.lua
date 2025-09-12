local json = require("json")
local utils = require("lib/utils")

local M = {}

function M.parse(data)
  local ok, out = pcall(json.decode, data)
  if not ok then
    error("Failed to parse JSON: " .. utils.dump(out))
  end
  return out
end

return M
