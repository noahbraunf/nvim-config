local parser = require("user.typst_sioyek_sync.parser")

describe("parse_jump", function()
  it("returns nil for non-jump input", function()
    assert.is_nil(parser.parse_jump("viewport,1 0 0\n"))
    assert.is_nil(parser.parse_jump(""))
    assert.is_nil(parser.parse_jump("\x00\x01binary"))
  end)

  it("parses a single jump entry", function()
    local r = parser.parse_jump("jump,2 100.5 200.25\n")
    assert.same({ page = 2, x = 100.5, y = 200.25 }, r)
  end)

  it("uses the first entry when multiple are present", function()
    local r = parser.parse_jump("jump,3 10 20,4 30 40\n")
    assert.same({ page = 3, x = 10, y = 20 }, r)
  end)

  it("ignores lines that don't start with jump,", function()
    local r = parser.parse_jump("garbage\njump,5 1 2\n")
    assert.same({ page = 5, x = 1, y = 2 }, r)
  end)

  it("tolerates trailing CR", function()
    local r = parser.parse_jump("jump,1 0 0\r\n")
    assert.same({ page = 1, x = 0, y = 0 }, r)
  end)
end)
