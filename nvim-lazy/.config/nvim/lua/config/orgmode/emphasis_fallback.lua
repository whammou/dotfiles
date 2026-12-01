-- Fallback emphasis highlighting for nvim-orgmode on tree-sitter-org 2.1.0.
--
-- Since nvim-orgmode/orgmode@e29856d (PR #1207) inline markup is parsed by the
-- grammar instead of the removed Lua markup highlighter. The 2.1.0 scanner only
-- opens markup when the delimiter is preceded by whitespace it can still consume
-- at its own lexer position, or by column 0 (src/scanner.c:
-- `valid_pre_char = indent_length > 0 || at_bol`). That drops emphasis
--   - at the start of a list item (`- *OBJECTIVE:* ...`, `1. *x*`, `- [ ] *x*`),
--     because the space after the bullet is consumed as a grammar extra,
--   - after the Emacs pre-chars `( - ' " {`,
-- and the grammar emits no markup nodes inside block contents at all, so
-- emphasis in `#+begin_quote` blocks is not parsed either.
--
-- This scans the buffer text with the Emacs pre/post char sets and adds
-- extmarks only for the spans the treesitter query did not capture.

local M = {}

local ns = vim.api.nvim_create_namespace("org-emphasis-fallback")

local MARKUP = {
  ["*"] = "@org.bold",
  ["/"] = "@org.italic",
  ["_"] = "@org.underline",
  ["+"] = "@org.strikethrough",
  ["~"] = "@org.code",
  ["="] = "@org.verbatim",
}

-- Treesitter capture names that already cover a span (leading '@' stripped).
local CAPTURED = {}
for _, hl in pairs(MARKUP) do
  CAPTURED[hl:sub(2)] = true
end

-- org-emphasis-regexp-components defaults (Emacs).
local PRE = { "(", "-", "'", '"', "{", "*", "/", "_", "+" }
local POST = { ")", "-", "}", '"', "'", ":", ";", "!", "\\", "[", ",", ".", "?", "*", "/", "_", "+" }

local function byte_set(list)
  local set = {}
  for _, ch in ipairs(list) do
    set[ch:byte()] = true
  end
  return set
end

local PRE_BYTE, POST_BYTE = byte_set(PRE), byte_set(POST)
local MARKER_BYTE = {}
for ch, hl in pairs(MARKUP) do
  MARKER_BYTE[ch:byte()] = hl
end

local SPACE, TAB = (" "):byte(), ("\t"):byte()

local function is_space_byte(b)
  return b == SPACE or b == TAB
end

local function is_open_byte(b)
  return b == nil or is_space_byte(b) or PRE_BYTE[b] == true
end

local function is_close_byte(b)
  return b == nil or is_space_byte(b) or POST_BYTE[b] == true
end

-- Blocks whose contents are literal; markup must stay unhighlighted there.
local LITERAL_BLOCK = {
  src = true,
  example = true,
  export = true,
  comment = true,
  macro = true,
}

-- Byte ranges covered by link URLs. Emphasis inside `[[url]]` is plain text;
-- a link description (`[[url][desc]]`) may contain markup.
local function link_ranges(line)
  local ranges = {}
  local pos = 1
  while true do
    local open = line:find("[[", pos, true)
    if not open then
      break
    end
    local close = line:find("]]", open + 2, true)
    if not close then
      break
    end
    local sep = line:find("][", open + 2, true)
    local stop = (sep and sep < close) and (sep + 1) or (close + 1)
    ranges[#ranges + 1] = { open - 1, stop }
    pos = close + 2
  end
  return ranges
end

local function in_ranges(ranges, col)
  for _, range in ipairs(ranges) do
    if col >= range[1] and col < range[2] then
      return true
    end
  end
  return false
end

---Emphasis spans on one line, as 0-based byte offsets.
---@param line string
---@return { open: integer, close: integer, hl: string }[]
local function spans(line)
  local result = {}
  local n = #line
  if n == 0 or not line:find("[*/_+~=]") then
    return result
  end

  local links = nil
  local i = 1
  while i <= n do
    local byte = line:byte(i)
    local hl = MARKER_BYTE[byte]
    if hl then
      local next_byte = i < n and line:byte(i + 1) or nil
      local opens = is_open_byte(i > 1 and line:byte(i - 1) or nil)
        and next_byte ~= nil
        and not is_space_byte(next_byte)
        and next_byte ~= byte

      local close = nil
      if opens then
        local j = i + 2
        while j <= n do
          if
            line:byte(j) == byte
            and not is_space_byte(line:byte(j - 1))
            and is_close_byte(j < n and line:byte(j + 1) or nil)
          then
            close = j
            break
          end
          j = j + 1
        end
      end

      if close then
        links = links or link_ranges(line)
        if not in_ranges(links, i - 1) then
          result[#result + 1] = { open = i - 1, close = close - 1, hl = hl }
        end
        i = close + 1
      else
        i = i + 1
      end
    else
      i = i + 1
    end
  end

  return result
end

---Rows/columns the treesitter highlights query already captured.
---@param bufnr integer
---@param wanted table<integer, boolean>
---@return table<integer, table<integer, boolean>>
local function captured(bufnr, wanted)
  local seen = {}
  if next(wanted) == nil then
    return seen
  end

  local ok_parser, parser = pcall(vim.treesitter.get_parser, bufnr, "org")
  if not ok_parser or not parser then
    return seen
  end
  local ok_tree, tree = pcall(function()
    return parser:parse()[1]
  end)
  if not ok_tree or not tree then
    return seen
  end
  local ok_query, query = pcall(vim.treesitter.query.get, "org", "highlights")
  if not ok_query or not query then
    return seen
  end

  pcall(function()
    for id, node in query:iter_captures(tree:root(), bufnr) do
      local name = query.captures[id]
      if name and CAPTURED[name] then
        local row, col = node:range()
        if wanted[row] then
          seen[row] = seen[row] or {}
          seen[row][col] = true
        end
      end
    end
  end)

  return seen
end

local function hide_markers()
  local ok, config = pcall(require, "orgmode.config")
  if ok and type(config) == "table" and config.org_hide_emphasis_markers ~= nil then
    return config.org_hide_emphasis_markers and true or false
  end
  return false
end

local function collect(bufnr)
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local candidates = {}
  local wanted = {}
  local literal = false

  for row, line in ipairs(lines) do
    local begin_name = line:match("^%s*#%+[Bb][Ee][Gg][Ii][Nn]_([%w_]+)")
    local end_name = line:match("^%s*#%+[Ee][Nn][Dd]_([%w_]+)")

    if literal then
      if end_name and LITERAL_BLOCK[end_name:lower()] then
        literal = false
      end
    elseif begin_name and LITERAL_BLOCK[begin_name:lower()] then
      literal = true
    else
      local found = spans(line)
      if #found > 0 then
        candidates[row - 1] = found
        wanted[row - 1] = true
      end
    end
  end

  return candidates, wanted
end

local function refresh(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) or vim.bo[bufnr].filetype ~= "org" then
    return
  end

  pcall(vim.api.nvim_buf_clear_namespace, bufnr, ns, 0, -1)

  local candidates, wanted = collect(bufnr)
  local seen = captured(bufnr, wanted)
  local conceal = hide_markers()

  for row, found in pairs(candidates) do
    for _, span in ipairs(found) do
      if not (seen[row] and seen[row][span.open]) then
        vim.api.nvim_buf_set_extmark(bufnr, ns, row, span.open + 1, {
          end_col = span.close,
          hl_group = span.hl,
          priority = 101,
        })
        if conceal then
          vim.api.nvim_buf_set_extmark(bufnr, ns, row, span.open, {
            end_col = span.open + 1,
            conceal = "",
            priority = 101,
          })
          vim.api.nvim_buf_set_extmark(bufnr, ns, row, span.close, {
            end_col = span.close + 1,
            conceal = "",
            priority = 101,
          })
        end
      end
    end
  end
end

local timers = {}

local function schedule_refresh(bufnr)
  local timer = timers[bufnr]
  if timer then
    timer:stop()
  else
    timer = vim.uv.new_timer()
    timers[bufnr] = timer
  end
  timer:start(120, 0, function()
    vim.schedule(function()
      refresh(bufnr)
    end)
  end)
end

local function setup(bufnr)
  local group = vim.api.nvim_create_augroup("org-emphasis-fallback-" .. bufnr, { clear = true })

  vim.api.nvim_create_autocmd({ "InsertLeave", "BufWritePost", "TextChanged" }, {
    buffer = bufnr,
    group = group,
    callback = function()
      schedule_refresh(bufnr)
    end,
  })

  vim.api.nvim_create_autocmd("BufWipeout", {
    buffer = bufnr,
    group = group,
    callback = function()
      local timer = timers[bufnr]
      if timer then
        timer:stop()
        timer:close()
        timers[bufnr] = nil
      end
    end,
  })

  -- The orgmode ftplugin calls vim.treesitter.start(); wait a tick so the
  -- parser exists when we look for already-captured spans.
  vim.schedule(function()
    refresh(bufnr)
  end)
end

vim.api.nvim_create_autocmd("FileType", {
  pattern = "org",
  callback = function(ev)
    local ok, err = pcall(setup, ev.buf)
    if not ok then
      vim.notify("orgmode emphasis fallback failed: " .. tostring(err), vim.log.levels.WARN)
    end
  end,
})

-- lazy.nvim loads this module during the FileType event itself (ft = "org"),
-- so the autocmd above is created too late to fire for the current buffer.
if vim.bo.filetype == "org" then
  local bufnr = vim.api.nvim_get_current_buf()
  vim.schedule(function()
    pcall(setup, bufnr)
  end)
end

M.refresh = refresh

return M
