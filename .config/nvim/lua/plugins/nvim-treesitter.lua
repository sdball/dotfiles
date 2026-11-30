-- Highlight, edit, and navigate code
--
-- Uses nvim-treesitter's `main` branch: the frozen `master` branch's query
-- directives break on Neovim 0.12 (e.g. markdown code-block injections in LSP
-- hover popups). `main` only installs parsers and queries; highlighting and
-- indentation are switched on per buffer below. Needs `tree-sitter-cli`
-- (brew install tree-sitter-cli) and a C compiler to build parsers.
local ensure_installed = {
  'bash', 'c', 'diff', 'eex', 'elixir', 'heex', 'html', 'lua', 'luadoc',
  'markdown', 'markdown_inline', 'query', 'vim', 'vimdoc',
}

-- Filetypes that keep vim's regex highlighting/indent alongside treesitter
-- (some, like Ruby, depend on it for indent rules).
local regex_highlighting = { ruby = true }

return {
  'nvim-treesitter/nvim-treesitter',
  branch = 'main',
  lazy = false, -- main does not support lazy-loading
  build = ':TSUpdate',
  config = function()
    local ts = require 'nvim-treesitter'
    ts.install(ensure_installed)

    local function start(buf, filetype)
      local lang = vim.treesitter.language.get_lang(filetype)
      if not lang or not pcall(vim.treesitter.start, buf, lang) then
        return false
      end
      if regex_highlighting[filetype] then
        vim.bo[buf].syntax = 'ON'
      else
        vim.bo[buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
      end
      return true
    end

    vim.api.nvim_create_autocmd('FileType', {
      group = vim.api.nvim_create_augroup('treesitter-start', { clear = true }),
      callback = function(args)
        if start(args.buf, args.match) then
          return
        end
        -- Auto-install a missing parser for this filetype, then start it.
        local lang = vim.treesitter.language.get_lang(args.match)
        if lang and vim.tbl_contains(ts.get_available(), lang) then
          ts.install({ lang }):await(function()
            if vim.api.nvim_buf_is_valid(args.buf) then
              start(args.buf, args.match)
            end
          end)
        end
      end,
    })
  end,
}
