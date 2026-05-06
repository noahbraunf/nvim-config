local M = {}

---Tested-good tinymist range (inclusive). Update when re-verifying against a new release.
M.MIN = { major = 0, minor = 14, patch = 0 }
M.MAX_EXCLUSIVE = { major = 0, minor = 15, patch = 0 }

---@param stdout string
---@return { major: integer, minor: integer, patch: integer }?
function M.parse_version(stdout)
  if not stdout then return nil end
  local maj, min, pat = stdout:match("v(%d+)%.(%d+)%.(%d+)")
  if not maj then return nil end
  return { major = tonumber(maj), minor = tonumber(min), patch = tonumber(pat) }
end

local function lt(a, b)
  if a.major ~= b.major then return a.major < b.major end
  if a.minor ~= b.minor then return a.minor < b.minor end
  return a.patch < b.patch
end

---@param ver { major: integer, minor: integer, patch: integer }
---@return boolean
function M.is_supported(ver)
  return not lt(ver, M.MIN) and lt(ver, M.MAX_EXCLUSIVE)
end

---Probe tinymist binary; return parsed version or nil. Emits a vim.notify warning if unsupported.
---@param bin string
---@return { major: integer, minor: integer, patch: integer }?
function M.probe(bin)
  local out = vim.fn.system(bin .. " --version")
  if vim.v.shell_error ~= 0 then
    vim.notify("typst-skim-sync: tinymist --version failed", vim.log.levels.WARN)
    return nil
  end
  local parsed = M.parse_version(out)
  if not parsed then
    vim.notify("typst-skim-sync: could not parse tinymist version", vim.log.levels.WARN)
    return nil
  end
  if not M.is_supported(parsed) then
    vim.notify(
      string.format(
        "typst-skim-sync: tinymist %d.%d.%d is outside tested range %d.%d.x — preview protocol may have changed",
        parsed.major, parsed.minor, parsed.patch,
        M.MIN.major, M.MIN.minor
      ),
      vim.log.levels.WARN
    )
  end
  return parsed
end

return M
