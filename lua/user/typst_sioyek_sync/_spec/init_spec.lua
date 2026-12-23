local m = require("user.typst_sioyek_sync")

describe("_pdf_path_for", function()
  it("rewrites .typ to .pdf", function()
    assert.equals("/a/b/foo.pdf", m._pdf_path_for("/a/b/foo.typ"))
  end)

  it("only replaces the trailing .typ", function()
    assert.equals("/a.typ.bak/foo.pdf", m._pdf_path_for("/a.typ.bak/foo.typ"))
  end)

  it("returns input unchanged when not a .typ path", function()
    assert.equals("/a/b/foo.md", m._pdf_path_for("/a/b/foo.md"))
  end)
end)
