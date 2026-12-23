return {
  "danymat/neogen",
  opts = function(_, opts)
    opts.languages = opts.languages or {}
    opts.languages.zig = require("user.neogen_zig")
  end,
}
