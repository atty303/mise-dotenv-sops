local M = {}

function M.is_windows()
  return package.config:sub(1, 1) == "\\"
end

function M.dump(o)
  if type(o) == "table" then
    local s = "{ "
    for k, v in pairs(o) do
      if type(k) ~= "number" then
        k = '"' .. k .. '"'
      end
      s = s .. "[" .. k .. "] = " .. M.dump(v) .. ","
    end
    return s .. "} "
  else
    return tostring(o)
  end
end

function M.try(f, catch)
  local ok, out = pcall(f)
  if not ok then
    catch(out)
  else
    return out
  end
end

function M.file_read(filename)
  local f = io.open(filename, "r")
  if not f then
    error("Failed to read file: " .. filename)
  end
  local data = f:read("*all")
  f:close()
  return data
end

function M.file_exists(filename)
  local f = io.open(filename, "r")
  if not f then
    return false
  end
  io.close(f)
  return true
end

function M.split_csv(s)
  local t = {}
  if not s or s == "" then
    return t
  end
  for part in s:gmatch("[^,%s]+") do
    table.insert(t, part)
  end
  return t
end

function M.table_length(t)
  local count = 0
  for _ in pairs(t) do
    count = count + 1
  end
  return count
end

return M
