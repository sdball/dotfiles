-- Run mix tests from Elixir buffers in one reusable terminal split.
--
--   <leader>tn  test nearest (the test under the cursor)
--   <leader>tf  test file (from a lib/ file, runs its matching test file)
--   <leader>tl  test last (re-run whatever ran last, from anywhere)
--   <leader>ta  test all
--   <leader>ti  test file including real-input tests (`--include input`)
--   <leader>ts  solve: `mix aoc.solve YEAR DAY` for an Advent of Code day
--   <leader>tq  close the results split (or press q inside it)
--   <leader>a   alternate between lib/foo.ex and test/foo_test.exs

local M = {}

local state = { buf = nil, win = nil, last = nil }

local function root()
  return vim.fs.root(0, 'mix.exs')
end

local function relpath(path, base)
  return vim.fs.relpath(base, path) or path
end

-- lib/x/y.ex <-> test/x/y_test.exs
local function alternate(rel)
  local lib = rel:match '^lib/(.+)%.ex$'
  if lib then
    return 'test/' .. lib .. '_test.exs'
  end
  local test = rel:match '^test/(.+)_test%.exs$'
  if test then
    return 'lib/' .. test .. '.ex'
  end
end

local function test_file(rel)
  if rel:match '_test%.exs$' then
    return rel
  end
  return alternate(rel)
end

local function run(cmd, dir)
  state.last = { cmd = cmd, dir = dir }
  vim.cmd 'silent! wall'

  local origin = vim.api.nvim_get_current_win()
  if state.win and vim.api.nvim_win_is_valid(state.win) then
    vim.api.nvim_set_current_win(state.win)
  else
    vim.cmd 'botright 15split'
    state.win = vim.api.nvim_get_current_win()
  end

  local old = state.buf
  vim.cmd 'enew'
  state.buf = vim.api.nvim_get_current_buf()
  vim.fn.jobstart(cmd, { term = true, cwd = dir })
  vim.keymap.set('n', 'q', function() M.close() end, { buffer = state.buf, desc = 'Close test results' })
  vim.cmd 'normal! G'
  if old and old ~= state.buf and vim.api.nvim_buf_is_valid(old) then
    vim.api.nvim_buf_delete(old, { force = true })
  end

  vim.api.nvim_set_current_win(origin)
end

function M.close()
  if state.win and vim.api.nvim_win_is_valid(state.win) then
    pcall(vim.api.nvim_win_close, state.win, true) -- fails only if it is the last window
  end
  state.win = nil
end

local function with_file(fn)
  return function()
    local dir = root()
    if not dir then
      return vim.notify('not in a mix project', vim.log.levels.WARN)
    end
    fn(dir, relpath(vim.api.nvim_buf_get_name(0), dir))
  end
end

M.nearest = with_file(function(dir, rel)
  if not rel:match '_test%.exs$' then
    return vim.notify('not a test file; try <leader>tf', vim.log.levels.WARN)
  end
  run('mix test ' .. rel .. ':' .. vim.fn.line '.', dir)
end)

M.file = with_file(function(dir, rel)
  local file = test_file(rel)
  if not file then
    return vim.notify('no test file for ' .. rel, vim.log.levels.WARN)
  end
  run('mix test ' .. file, dir)
end)

M.input = with_file(function(dir, rel)
  local file = test_file(rel)
  if not file then
    return vim.notify('no test file for ' .. rel, vim.log.levels.WARN)
  end
  run('mix test --include input ' .. file, dir)
end)

M.all = with_file(function(dir)
  run('mix test', dir)
end)

M.solve = with_file(function(dir, rel)
  local year, day = rel:match 'y(%d%d%d%d)/day(%d%d)'
  if not year then
    return vim.notify('not an Advent of Code day file', vim.log.levels.WARN)
  end
  run(('mix aoc.solve %s %d'):format(year, tonumber(day)), dir)
end)

function M.last()
  if not state.last then
    return vim.notify('nothing has run yet', vim.log.levels.WARN)
  end
  run(state.last.cmd, state.last.dir)
end

M.alternate = with_file(function(dir, rel)
  local alt = alternate(rel)
  if not alt then
    return vim.notify('no alternate for ' .. rel, vim.log.levels.WARN)
  end
  vim.cmd.edit(vim.fs.joinpath(dir, alt))
end)

function M.setup()
  local map = function(keys, fn, desc)
    vim.keymap.set('n', keys, fn, { desc = desc })
  end
  map('<leader>tn', M.nearest, '[T]est [N]earest')
  map('<leader>tf', M.file, '[T]est [F]ile')
  map('<leader>tl', M.last, '[T]est [L]ast')
  map('<leader>ta', M.all, '[T]est [A]ll')
  map('<leader>ti', M.input, '[T]est file with real [I]nput')
  map('<leader>ts', M.solve, '[T]est: [S]olve AoC day')
  map('<leader>tq', M.close, '[T]est results: [Q]uit')
  map('<leader>a', M.alternate, '[A]lternate lib/test file')
end

return M
