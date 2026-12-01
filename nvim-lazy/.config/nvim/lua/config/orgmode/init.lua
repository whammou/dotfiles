local dir = require("config.orgmode.directories")
local base_dir = dir.base_dir
local date = os.date("%y%m")
local Menu = require("org-modern.menu")

require("orgmode").setup({
  org_agenda_files = { base_dir .. "**/*.org" },
  org_agenda_text_search_extra_files = { "agenda-archives" },
  org_agenda_current_time_string = " now ────────",
  org_agenda_hide_empty_blocks = true,
  org_agenda_remove_tags = true,
  org_default_notes_file = base_dir .. "capture.org",
  org_log_into_drawer = "LOGBOOK",
  org_highlight_latex_and_related = "entities",
  org_use_property_inheritance = true,
  org_archive_location = "./.logs/" .. date .. "/archive_%s",
  org_agenda_time_grid = {
    times = vim.tbl_map(function(x)
      return x * 100
    end, vim.fn.range(24)),
    time_separator = "─────",
    time_label = "──────────────",
  },
  org_return_uses_meta_return = false,
  org_ellipsis = "",
  org_hide_leading_stars = false,
  org_hide_emphasis_markers = true,
  org_adapt_indentation = false,
  org_startup_indented = false,
  org_startup_folded = "inherit",
  win_split_mode = "auto",
  win_border = "single",
  org_id_link_to_org_use_id = true,
  org_use_tag_inheritance = true,
  org_tags_exclude_from_inheritance = { "meta" },
  org_tags_column = 0,
  org_cycle_separator_lines = 0,
  org_blank_before_new_entry = { heading = false, plain_list_item = false },
  org_priority_highest = "A",
  org_priority_default = "D",
  org_priority_lowest = "F",
  org_deadline_warning_days = 7,
  org_todo_repeat_to_state = "RECR",
  org_todo_keywords = {
    "TODO(t)", "OPEN(y)", "DOIN(d)", "PROG(g)", "INTR(q)",
    "PEND(p)", "OUTL(o)", "WAIT(w)", "EXPL(x)", "FDBK(b)", "NEXT(n)",
    "TARGET(h)", "IDEA(i)", "TEST(s)", "RECR(l)", "|",
    "PRTL(r)", "DONE(f)", "RVIW(v)", "ABRT(a)", "CLSD(c)",
  },
  input = { use_vim_ui = true },
  folds = { colored = true },

  org_todo_keyword_faces = {
    TODO = ":foreground #775289 :weight bold :slant italic",
    OPEN = ":foreground #775289 :weight bold :slant italic",
    RECR = ":foreground #775289 :weight bold :slant italic",
    DOIN = ":foreground #3F717B :weight bold :slant italic",
    PROG = ":foreground #607857 :weight bold :slant italic",
    PEND = ":foreground #5c6370 :weight bold :slant italic",
    OUTL = ":foreground #5c6370 :weight bold :slant italic",
    IDEA = ":foreground #5c6370 :weight bold :slant italic",
    INTR = ":foreground #6e594f :weight bold :slant italic",
    WAIT = ":foreground #6e594f :weight bold :slant italic",
    EXPL = ":foreground #6e594f :weight bold :slant italic",
    FDBK = ":foreground #6e594f :weight bold :slant italic",
    TEST = ":foreground #6e594f :weight bold :slant italic",
    NEXT = ":foreground #456E92 :weight bold :slant italic",
    TARGET = ":foreground #775289 :weight bold :slant italic",
    RVIW = ":foreground #e5c07b :weight bold :slant italic",
    PRTL = ":foreground #e5c07b :weight bold :slant italic",
    ABRT = ":foreground #e86671 :weight bold :slant italic",
    DONE = ":foreground #98c379 :weight bold :slant italic",
    CLSD = ":foreground #5c6370 :weight bold :slant italic",
  },

  ui = {
    agenda = {
      preview_window = {
        wrap = true,
        border = "single",
        anchor_bias = "above",
        focusable = true,
      },
    },
    menu = {
      handler = function(data)
        return Menu:new({
          window = {
            margin = { 1, 0, 1, 0 },
            padding = { 0, 1, 0, 1 },
            title_pos = "center",
            border = "single",
            zindex = 1000,
          },
          icons = {
            separator = "➜",
          },
        }):open(data)
      end,
    },
  },

  mappings = {
    global = {
      org_capture = "<leader>oc",
    },
    org = {
      org_cycle = false,
      org_toggle_checkbox = "<Leader>oC",
      org_return = false,
    },
  },
  agenda = {
    preview_window = {
      border = "single",
    },
  },
})

-- Emphasis in block contents used to be patched here via
-- orgmode.colors.highlighter.markup. nvim-orgmode@e29856d removed that module
-- (markup is parsed by the grammar now), so the patch was a silent no-op.
-- config.orgmode.emphasis_fallback covers block contents and the other spans
-- tree-sitter-org 2.1.0 misses.

vim.api.nvim_create_autocmd("FileType", {
  pattern = "orgagenda",
  group = vim.api.nvim_create_augroup("OrgBulkActionsLoader", { clear = true }),
  callback = function(event)
    require("config.orgmode.bulk_actions").attach(event.buf)
  end,
})

return {
  require("config.orgmode.server"),
  require("config.orgmode.highlights"),
  require("config.orgmode.emphasis_fallback"),
  require("config.orgmode.ui"),
  require("config.orgmode.options"),
  require("config.orgmode.capture_patch"),
  require("config.orgmode.roam"),
  require("config.orgmode.editor"),
  require("config.orgmode.goto_id"),
  require("config.orgmode.hyperlinks"),
  require("config.orgmode.exports"),
  require("config.orgmode.agenda"),
}
