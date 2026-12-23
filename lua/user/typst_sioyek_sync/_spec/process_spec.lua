local process = require("user.typst_sioyek_sync.process")

describe("_scan_hosts", function()
  it("extracts data plane host", function()
    local s = process._scan_hosts("Data plane server listening on: 127.0.0.1:23625\n")
    assert.equals("127.0.0.1:23625", s.data)
    assert.is_nil(s.control)
  end)

  it("extracts control plane host", function()
    local s = process._scan_hosts("Control plane server listening on: 127.0.0.1:23626\n")
    assert.equals("127.0.0.1:23626", s.control)
  end)

  it("tolerates the legacy 'Control panel' typo", function()
    local s = process._scan_hosts("Control panel server listening on: 127.0.0.1:23626\n")
    assert.equals("127.0.0.1:23626", s.control)
  end)

  it("extracts both when interleaved across lines", function()
    local s = process._scan_hosts(
      "Data plane server listening on: 127.0.0.1:1\nUnrelated\nControl plane server listening on: 127.0.0.1:2\n"
    )
    assert.equals("127.0.0.1:1", s.data)
    assert.equals("127.0.0.1:2", s.control)
  end)

  it("returns empty table on no match", function()
    assert.same({}, process._scan_hosts("nothing interesting"))
  end)
end)
