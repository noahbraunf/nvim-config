local control = require("user.typst_sioyek_sync.control")

describe("control message builders", function()
  it("build_panel_scroll_to encodes the expected shape with 0-indexed positions", function()
    assert.same(
      { event = "panelScrollTo", filepath = "/x.typ", line = 4, character = 7 },
      control.build_panel_scroll_to("/x.typ", 4, 7)
    )
  end)

  it("build_update_memory_file wraps a single file in the {files: {path: content}} map", function()
    assert.same(
      { event = "updateMemoryFiles", files = { ["/x.typ"] = "hello\n" } },
      control.build_update_memory_file("/x.typ", "hello\n")
    )
  end)
end)

describe("control send", function()
  it("scroll_to invokes ctrl.send with the panelScrollTo payload", function()
    local sent
    local fake = { send = function(msg) sent = msg end }
    control.scroll_to(fake, "/x.typ", 4, 7)
    assert.same({ event = "panelScrollTo", filepath = "/x.typ", line = 4, character = 7 }, sent)
  end)

  it("update_memory_file invokes ctrl.send with the updateMemoryFiles payload", function()
    local sent
    local fake = { send = function(msg) sent = msg end }
    control.update_memory_file(fake, "/x.typ", "hi")
    assert.same({ event = "updateMemoryFiles", files = { ["/x.typ"] = "hi" } }, sent)
  end)
end)
