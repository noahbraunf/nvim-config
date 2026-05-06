local M = {}

---Scan a chunk of websocat stdout for the first `jump,<page> <x> <y>,...` line.
---Returns nil if no jump line is present (binary frames, viewport echoes, etc.).
---@param chunk string
---@return { page: integer, x: number, y: number }?
function M.parse_jump_lines(chunk)
  if not chunk or chunk == "" then
    return nil
  end
  for line in chunk:gmatch("[^\n]+") do
    local stripped = line:gsub("\r$", "")
    local body = stripped:match("^jump,(.+)$")
    if body then
      local first = body:match("^([^,]+)")
      if first then
        local page, x, y = first:match("^(%d+)%s+(%-?[%d%.]+)%s+(%-?[%d%.]+)$")
        if page then
          return { page = tonumber(page), x = tonumber(x), y = tonumber(y) }
        end
      end
    end
  end
  return nil
end

return M
