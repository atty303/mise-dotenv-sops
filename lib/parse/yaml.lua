local cmd = require("cmd")
local json = require("json")
local log = require("lib/log")
local utils = require("lib/utils")
local tinyyaml = require("vendor/lua-tinyyaml/tinyyaml")

local M = {}

local function parse_tinyyaml(data)
  local ok, out = pcall(tinyyaml.parse, data)
  if ok then
    log:debug("YAML parsed via lua-tinyyaml: " .. type(out))
    log:debug(out)
    return out
  else
    log:warning("Failed to parse YAML via lua-tinyyaml")
  end
end

local function parse_yq(path)
  -- windows: echo "file" -> "file"
  -- posix(shell): echo "file" -> file
  local repl = utils.is_windows() and "%s" or "%q"

  local command = ("yq eval -o json " .. repl):format(path)
  log:debug("executing " .. command)
  local ok, out = pcall(cmd.exec, command)
  if not ok then
    error("Failed decode YAML with yq: " .. utils.dump(out))
  end

  log:debug("YAML parsed to JSON via yq: " .. type(out))
  log:debug(utils.dump(out))

  local ok1, out1 = pcall(json.decode, out)
  if not ok1 then
    error("Failed parse JSON: " .. utils.dump(out1))
  end

  return out1
end

--@param data string
--@param options table
--@return table
function M.parse(filename, data, options)
  if not (options and options.yq) then
    local parsed = parse_tinyyaml(data)
    if parsed ~= nil then
      return parsed
    end
  end

  return parse_yq(filename)
end

return M
