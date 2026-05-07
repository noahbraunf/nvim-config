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
    assert.is_not_nil(js:find([[Path%("/tmp/wei\"rd%.pdf"%)]])
                   or js:find([[Path%("/tmp/wei\\"rd%.pdf"%)]]))
  end)
end)

describe("skim shell wrapper", function()
  local original_system, original_shell_error

  before_each(function()
    original_system = vim.fn.system
    original_shell_error = vim.v.shell_error
  end)

  after_each(function()
    vim.fn.system = original_system
  end)

  it("passes JXA via osascript -l JavaScript -e", function()
    local captured
    vim.fn.system = function(cmd) captured = cmd; return "" end
    skim.open_pdf("/tmp/foo.pdf")
    assert.is_not_nil(captured:find("osascript %-l JavaScript %-e"))
  end)

  it("escapes single quotes in the JXA payload for the shell", function()
    local captured
    vim.fn.system = function(cmd) captured = cmd; return "" end
    skim.open_pdf("/tmp/it's.pdf")
    -- a bare ' inside the single-quoted shell argument would close it; verify our '\'' escape
    assert.is_not_nil(captured:find("'\\''"))
  end)

  it("is_installed invokes osascript with the Skim id query", function()
    local captured
    vim.fn.system = function(cmd) captured = cmd; return "" end
    skim.is_installed()
    assert.is_not_nil(captured:find("osascript"))
    assert.is_not_nil(captured:find("Skim"))
    assert.is_not_nil(captured:find("%.id%(%)"))
  end)
end)
