-- https://ziglang.org/documentation/master/#Doc-Comment-Guidance
-- Omit information apparent from names; repeat useful docs across similar functions.
-- Use "assume" for invariants whose violation causes unchecked Illegal Behavior.
-- Use "assert" for invariants whose violation causes safety-checked Illegal Behavior.
-- Signature details below are Markdown aids, with editable descriptions.
local item = require("neogen.types.template").item
local containers = {
  struct_declaration = true,
  enum_declaration = true,
  union_declaration = true,
  opaque_declaration = true,
}

local function namespace_member(node)
  local parent = node:parent()
  return parent and (parent:type() == "source_file" or containers[parent:type()])
end

local function declaration(node)
  if containers[node:type()] then
    local parent = node:parent()
    if parent and parent:type() == "variable_declaration" and namespace_member(parent) then
      return parent
    end
  elseif node:type() == "source_file" or namespace_member(node) then
    return node
  end
end

local function can_annotate(node)
  local target = declaration(node)
  if not target then
    return false
  end
  if target:type() == "source_file" then
    return true
  end

  -- Neogen inserts whole lines. An inline declaration needs to be split first.
  local row, col = target:range()
  local line = vim.api.nvim_buf_get_lines(0, row, row + 1, false)[1]
  return line:sub(1, col):match("^%s*$") ~= nil
end

local function inline_text(node)
  -- Fold multiline types without changing spaces inside quoted identifiers.
  return (vim.treesitter.get_node_text(node, 0):gsub("\r?\n%s*", " "))
end

local function code(text)
  local longest = 0
  for ticks in text:gmatch("`+") do
    longest = math.max(longest, #ticks)
  end
  local delimiter = ("`"):rep(longest + 1)
  if text:sub(1, 1) == "`" or text:sub(-1) == "`" then
    text = " " .. text .. " "
  end
  return delimiter .. text .. delimiter
end

local function extract_function(node)
  local result = {}
  local parameters = {}
  for child in node:iter_children() do
    if child:type() == "parameters" then
      -- Only direct parameters: function pointer types have parameter lists too.
      for parameter in child:iter_children() do
        if parameter:type() == "parameter" then
          local name = parameter:field("name")[1]
          local parameter_type = parameter:field("type")[1]
          local modifiers = {}
          for token in parameter:iter_children() do
            if token:type() == "comptime" or token:type() == "noalias" then
              modifiers[#modifiers + 1] = token:type() .. " "
            end
          end
          local label = parameter_type and inline_text(parameter_type) or inline_text(parameter)
          if name then
            label = inline_text(name) .. ": " .. label
          end
          parameters[#parameters + 1] = code(table.concat(modifiers) .. label)
        end
      end
    end
  end
  if #parameters > 0 then
    result[item.Parameter] = parameters
  end

  local return_type = node:field("type")[1]
  if not return_type then
    return result
  end
  local return_text = inline_text(return_type)
  local return_item = return_text == "noreturn" and item.ReturnTypeHint or item.Return
  result[return_item] = { code(return_text) }
  if return_type:type() ~= "error_union_type" then
    return result
  end

  local errors, seen = {}, {}
  local function add_error(value)
    if not seen[value] then
      seen[value] = true
      errors[#errors + 1] = code(value)
    end
  end
  local error_set = return_type:field("error")[1]
  if error_set and error_set:type() == "error_set_declaration" then
    for value in error_set:iter_children() do
      if value:type() == "identifier" then
        add_error("error." .. inline_text(value))
      end
    end
    if #errors == 0 then
      return result -- An empty error set cannot return errors.
    end
  else
    local function returned_errors(current)
      local kind = current:type()
      if kind == "function_declaration" or containers[kind] then
        return -- A generic factory's methods have their own errors.
      end
      if kind == "return_expression" then
        for value in current:iter_children() do
          if value:type() == "error_type" then
            add_error(inline_text(value))
          end
        end
      end
      for child in current:iter_children() do
        if child:named() then
          returned_errors(child)
        end
      end
    end
    local body = node:field("body")[1]
    if body then
      returned_errors(body)
    end
  end
  result[item.HasThrow] = { error_set and code(inline_text(error_set)) or "inferred" }
  if #errors > 0 then
    result[item.Throw] = errors
  end
  return result
end

return {
  parent = {
    func = { "function_declaration" },
    class = { "struct_declaration", "enum_declaration", "union_declaration", "opaque_declaration" },
    type = { "variable_declaration", "container_field" },
    file = { "source_file" },
  },
  locator = function(info, parents)
    local node = info.current or info.root
    local row, col = unpack(vim.api.nvim_win_get_cursor(0))
    local line = vim.api.nvim_buf_get_lines(0, row - 1, row, false)[1]
    local first = line:find("%S")
    if first and col < first - 1 then
      -- Indentation belongs to the enclosing namespace in Tree-sitter. Resolve
      -- the declaration on this line before walking up to an outer function.
      node = info.root:named_descendant_for_range(row - 1, first - 1, row - 1, first - 1)
    end
    while node do
      if vim.tbl_contains(parents, node:type()) and can_annotate(node) then
        return node
      end

      -- A cursor on `const Name` is outside the container expression itself.
      if node:type() == "variable_declaration" and namespace_member(node) then
        for child in node:iter_children() do
          if containers[child:type()] and vim.tbl_contains(parents, child:type()) and can_annotate(child) then
            return child
          end
        end
      end
      node = node:parent()
    end
  end,
  data = {
    func = { function_declaration = { ["0"] = { extract = extract_function } } },
    class = {},
    type = {},
    file = {},
  },
  template = {
    annotation_convention = "zigdoc",
    use_default_comment = false,
    position = function(node, kind)
      if kind == "file" then
        -- //! must precede every declaration in the file's namespace.
        return 0, 0
      end
      local row, col = declaration(node):range()
      return row, col
    end,
    zigdoc = {
      { nil, "/// $1", { type = { "func", "class", "type" } } },
      { nil, "/// $1", { no_results = true, type = { "func", "class", "type" } } },
      { item.Parameter, "/// - %s: $1", { before_first_item = { "///", "/// Parameters:" } } },
      { item.Return, "/// Returns (%s): $1", { before_first_item = { "///" } } },
      { item.ReturnTypeHint, "/// Does not return (%s): $1", { before_first_item = { "///" } } },
      { item.HasThrow, "/// Errors (%s): $1", { before_first_item = { "///" } } },
      { item.Throw, "/// - %s: $1" },
      { nil, "//! $1", { no_results = true, type = { "file" } } },
    },
  },
}
