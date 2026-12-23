local v = require("user.typst_sioyek_sync.version")

describe("parse_version", function()
  it("parses a tinymist --version output line", function()
    local stdout =
      "tinymist \nBuild Timestamp:     2026-09-01T01:55:52.885851000Z\nBuild Git Describe:  v0.15.8-dirty\n"
    assert.same({ major = 0, minor = 15, patch = 8 }, v.parse_version(stdout))
  end)

  it("returns nil when no version is present", function()
    assert.is_nil(v.parse_version("garbage"))
  end)

  it("handles a clean v0.15.0 tag", function()
    assert.same({ major = 0, minor = 15, patch = 0 }, v.parse_version("Build Git Describe:  v0.15.0\n"))
  end)
end)

describe("is_supported", function()
  it("accepts 0.15.x", function()
    assert.is_true(v.is_supported({ major = 0, minor = 15, patch = 0 }))
    assert.is_true(v.is_supported({ major = 0, minor = 15, patch = 8 }))
  end)

  it("rejects older minor", function()
    assert.is_false(v.is_supported({ major = 0, minor = 14, patch = 99 }))
  end)

  it("rejects newer minor", function()
    assert.is_false(v.is_supported({ major = 0, minor = 16, patch = 0 }))
  end)
end)

describe("probe", function()
  local original_system, original_notify

  before_each(function()
    original_system = vim.system
    original_notify = vim.notify
  end)

  after_each(function()
    vim.system = original_system
    vim.notify = original_notify
  end)

  it("runs tinymist --version with structured arguments", function()
    local captured
    vim.system = function(cmd, opts)
      captured = { cmd = cmd, opts = opts }
      return {
        wait = function()
          return { code = 0, stdout = "Build Git Describe: v0.15.8\n" }
        end,
      }
    end

    assert.same({ major = 0, minor = 15, patch = 8 }, v.probe("/tmp/tinymist test"))
    assert.same({ "/tmp/tinymist test", "--version" }, captured.cmd)
    assert.same({ text = true }, captured.opts)
  end)

  it("warns and returns nil when the command fails", function()
    local notification
    vim.system = function()
      return {
        wait = function()
          return { code = 1, stdout = "" }
        end,
      }
    end
    vim.notify = function(message, level)
      notification = { message, level }
    end

    assert.is_nil(v.probe("tinymist"))
    assert.same({ "typst-sioyek-sync: tinymist --version failed", vim.log.levels.WARN }, notification)
  end)

  it("warns and returns nil when the command cannot start", function()
    local notification
    vim.system = function()
      error("not executable")
    end
    vim.notify = function(message, level)
      notification = { message, level }
    end

    assert.is_nil(v.probe("tinymist"))
    assert.same({ "typst-sioyek-sync: tinymist --version failed", vim.log.levels.WARN }, notification)
  end)

  it("preserves the parse warning for unexpected output", function()
    local notification
    vim.system = function()
      return {
        wait = function()
          return { code = 0, stdout = "tinymist development build\n" }
        end,
      }
    end
    vim.notify = function(message, level)
      notification = { message, level }
    end

    assert.is_nil(v.probe("tinymist"))
    assert.same({ "typst-sioyek-sync: could not parse tinymist version", vim.log.levels.WARN }, notification)
  end)

  it("returns the version while warning outside the tested 0.15.x range", function()
    local notification
    vim.system = function()
      return {
        wait = function()
          return { code = 0, stdout = "Build Git Describe: v0.16.0\n" }
        end,
      }
    end
    vim.notify = function(message, level)
      notification = { message, level }
    end

    assert.same({ major = 0, minor = 16, patch = 0 }, v.probe("tinymist"))
    assert.is_not_nil(notification[1]:find("outside tested range 0.15.x", 1, true))
    assert.equals(vim.log.levels.WARN, notification[2])
  end)
end)
