local skim = require("user.typst_skim_sync.skim")

describe("skim builders", function()
  it("_build_open_pdf_js embeds the path and opens it", function()
    local js = skim._build_open_pdf_js("/tmp/foo.pdf")
    assert.is_not_nil(js:find('Application%("Skim"%)'))
    assert.is_not_nil(js:find('Path%("/tmp/foo%.pdf"%)'))
    assert.is_not_nil(js:find("app%.open"))
  end)

  it("_build_goto_js converts 1-based page to 0-indexed pages[]", function()
    local js = skim._build_goto_js("/tmp/foo.pdf", 3, 100.5, 200)
    assert.is_not_nil(js:find("pages%[2%]"))
    assert.is_not_nil(js:find("x: 100%.5"))
    -- y is flipped at runtime (h - y + offset) so the JS embeds the raw y value
    assert.is_not_nil(js:find("h %- 200"))
  end)

  it("_build_goto_js queries page bounds for y-flip and applies scroll_offset_pt", function()
    skim.scroll_offset_pt = 60
    local js = skim._build_goto_js("/tmp/foo.pdf", 1, 0, 0)
    assert.is_not_nil(js:find("mediaBounds"))
    assert.is_not_nil(js:find("Math%.abs"))
    assert.is_not_nil(js:find("scaleFactor"))
    -- offset is divided by scale factor to keep visual offset constant across zoom
    assert.is_not_nil(js:find("60 / sf"))
  end)

  it("_build_open_pdf_js escapes embedded quotes via %q", function()
    local js = skim._build_open_pdf_js([[/tmp/wei"rd.pdf]])
    -- The raw " must not appear unescaped inside Path("...")
    assert.is_not_nil(js:find([[Path%("/tmp/wei\"rd%.pdf"%)]]) or js:find([[Path%("/tmp/wei\\"rd%.pdf"%)]]))
  end)
end)

describe("skim process wrapper", function()
  local original_system

  before_each(function()
    original_system = vim.system
  end)

  after_each(function()
    vim.system = original_system
  end)

  local function mock_system(result)
    local captured
    vim.system = function(cmd, opts)
      captured = { cmd = cmd, opts = opts }
      return {
        wait = function()
          return result or { code = 0 }
        end,
      }
    end
    return function()
      return captured
    end
  end

  it("passes JXA to osascript as structured arguments", function()
    local get_captured = mock_system()
    skim.open_pdf("/tmp/foo.pdf")
    local captured = get_captured()
    assert.same({ "osascript", "-l", "JavaScript", "-e" }, vim.list_slice(captured.cmd, 1, 4))
    assert.is_not_nil(captured.cmd[5]:find('Path("/tmp/foo.pdf")', 1, true))
    assert.same({ text = true }, captured.opts)
  end)

  it("passes single quotes literally without shell escaping", function()
    local get_captured = mock_system()
    skim.open_pdf("/tmp/it's.pdf")
    assert.is_not_nil(get_captured().cmd[5]:find("/tmp/it's.pdf", 1, true))
  end)

  it("is_installed invokes osascript with the Skim id query", function()
    local get_captured = mock_system()
    skim.is_installed()
    local captured = get_captured()
    assert.same({ "osascript", "-l", "JavaScript", "-e" }, vim.list_slice(captured.cmd, 1, 4))
    assert.is_not_nil(captured.cmd[5]:find("Skim"))
    assert.is_not_nil(captured.cmd[5]:find("%.id%(%)"))
  end)

  it("returns false when osascript exits unsuccessfully", function()
    mock_system({ code = 1 })
    assert.is_false(skim.open_pdf("/tmp/foo.pdf"))
    assert.is_false(skim.is_installed())
  end)

  it("returns false when osascript cannot be started", function()
    vim.system = function()
      error("not executable")
    end
    assert.is_false(skim.open_pdf("/tmp/foo.pdf"))
    assert.is_false(skim.is_installed())
  end)
end)
