local sioyek = require("user.typst_sioyek_sync.sioyek")

describe("sioyek builders", function()
  it("_build_open_args reuses the window and passes the path as one argv entry", function()
    assert.same({ "sioyek", "--reuse-window", "/tmp/it's a.pdf" }, sioyek._build_open_args("sioyek", "/tmp/it's a.pdf"))
  end)

  it("_build_goto_args keeps the 1-based page and passes y unflipped", function()
    local argv = sioyek._build_goto_args("sioyek", "/tmp/foo.pdf", 3, 200)
    assert.same({
      "sioyek",
      "--reuse-window",
      "--nofocus",
      "--page",
      "3",
      "--yloc",
      "200.00",
      "/tmp/foo.pdf",
    }, argv)
  end)

  it("_build_goto_args never sets --xloc (would shift the page sideways)", function()
    local argv = sioyek._build_goto_args("sioyek", "/tmp/foo.pdf", 1, 0)
    assert.is_false(vim.tbl_contains(argv, "--xloc"))
  end)
end)

describe("sioyek process wrapper", function()
  local original_system, original_exe

  before_each(function()
    original_system = vim.system
    original_exe = sioyek.exe
  end)

  after_each(function()
    vim.system = original_system
    sioyek.exe = original_exe
  end)

  local function mock_system()
    local captured
    vim.system = function(cmd, opts)
      captured = { cmd = cmd, opts = opts }
      return {
        wait = function()
          error("sioyek bridge must never block on the viewer process")
        end,
      }
    end
    return function()
      return captured
    end
  end

  it("spawns detached and does not wait", function()
    sioyek.exe = function() return "sioyek" end
    local get_captured = mock_system()
    assert.is_true(sioyek.open_pdf("/tmp/foo.pdf"))
    local captured = get_captured()
    assert.same({ "sioyek", "--reuse-window", "/tmp/foo.pdf" }, captured.cmd)
    assert.is_true(captured.opts.detach)
  end)

  it("goto_page forwards page and y", function()
    sioyek.exe = function() return "sioyek" end
    local get_captured = mock_system()
    assert.is_true(sioyek.goto_page("/tmp/foo.pdf", 2, 10, 42.5))
    assert.same("2", get_captured().cmd[5])
    assert.same("42.50", get_captured().cmd[7])
  end)

  it("returns false when sioyek is not found", function()
    sioyek.exe = function() return nil end
    assert.is_false(sioyek.is_installed())
    assert.is_false(sioyek.open_pdf("/tmp/foo.pdf"))
    assert.is_false(sioyek.goto_page("/tmp/foo.pdf", 1, 0, 0))
  end)

  it("returns false when the process cannot be started", function()
    sioyek.exe = function() return "sioyek" end
    vim.system = function()
      error("not executable")
    end
    assert.is_false(sioyek.open_pdf("/tmp/foo.pdf"))
  end)
end)
