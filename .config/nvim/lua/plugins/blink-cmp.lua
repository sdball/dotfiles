return { -- Autocompletion: LSP (e.g. Expert), file paths, snippets, buffer words
  'saghen/blink.cmp',
  version = '1.*', -- release tags ship a prebuilt Rust fuzzy matcher
  event = 'VimEnter',
  opts = {
    -- 'default' keeps Vim's own completion keys:
    --   <C-y> accept, <C-n>/<C-p> next/previous, <C-space> open (or show docs), <C-e> close
    --   <C-k> toggle signature help, <Tab>/<S-Tab> jump through snippet fields
    -- Switch to 'super-tab' to accept with <Tab>, or 'enter' to accept with <CR>.
    keymap = { preset = 'default' },

    completion = {
      -- Show the selected item's docs (e.g. Elixir @doc) beside the menu.
      documentation = { auto_show = true, auto_show_delay_ms = 300 },
    },

    sources = {
      default = { 'lsp', 'path', 'snippets', 'buffer', 'lazydev' },
      providers = {
        lazydev = { module = 'lazydev.integrations.blink', score_offset = 100 },
      },
    },

    -- Show the function signature while typing arguments.
    signature = { enabled = true },

    fuzzy = { implementation = 'prefer_rust_with_warning' },
  },
}
