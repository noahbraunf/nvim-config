local v = require("user.typst_skim_sync.version")

describe("parse_version", function()
  it("parses a tinymist --version output line", function()
    local stdout = "tinymist \nBuild Timestamp:     2026-04-05T01:55:52.885851000Z\nBuild Git Describe:  v0.14.16-dirty\n"
    assert.same({ major = 0, minor = 14, patch = 16 }, v.parse_version(stdout))
  end)

  it("returns nil when no version is present", function()
    assert.is_nil(v.parse_version("garbage"))
  end)

  it("handles a clean v0.14.0 tag", function()
    assert.same({ major = 0, minor = 14, patch = 0 }, v.parse_version("Build Git Describe:  v0.14.0\n"))
  end)
end)

describe("is_supported", function()
  it("accepts 0.14.x", function()
    assert.is_true(v.is_supported({ major = 0, minor = 14, patch = 0 }))
    assert.is_true(v.is_supported({ major = 0, minor = 14, patch = 16 }))
  end)

  it("rejects older minor", function()
    assert.is_false(v.is_supported({ major = 0, minor = 13, patch = 99 }))
  end)

  it("rejects newer minor", function()
    assert.is_false(v.is_supported({ major = 0, minor = 15, patch = 0 }))
  end)
end)
