-- Run mix tests from Elixir buffers in a terminal whose output opens in a float.
--
--   <leader>tn  test nearest: the test under the cursor; from a lib/ file, the
--               last test picked this way in its test file (else the whole file)
--   <leader>tf  test file (from a lib/ file, runs its matching test file)
--   <leader>tl  test last (re-run whatever ran last, from anywhere)
--   <leader>ta  test all
--   <leader>ti  test file including real-input tests (`--include input`)
--   <leader>ts  solve: `mix aoc.solve YEAR DAY` for an Advent of Code day
--   <leader>to  open the output in a large float, from the top (where dbg/IO.inspect
--               output lands); q closes it. Every run opens it when it finishes.
--   <leader>tq  close the output float (or press q inside it)
--
-- When a run finishes, a notification shows its summary line (or AoC answers).
--   <leader>a   alternate between lib/foo.ex and test/foo_test.exs

local M = {}

local state = { buf = nil, win = nil, last = nil, nearest = {} }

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

-- The line worth showing when a run ends: ExUnit's "N tests, M failures"
-- summary, or `mix aoc.solve`'s answers.
local function summarize(buf, code)
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local answers = {}
  for i = #lines, 1, -1 do
    local line = vim.trim(lines[i])
    if line:match '%d+ tests?, %d+ failures?' then
      return line
    end
    if line:match '^part %d: ' then
      table.insert(answers, 1, line)
    end
  end
  if #answers > 0 then
    return table.concat(answers, '  ·  ')
  end
  return 'exited with status ' .. code
end

-- The float that shows a run's output: large, centered, titled with the command.
local function float_config()
  local width = math.floor(vim.o.columns * 0.9)
  local height = math.floor(vim.o.lines * 0.85)
  return {
    relative = 'editor',
    width = width,
    height = height,
    row = math.floor((vim.o.lines - height) / 2) - 1,
    col = math.floor((vim.o.columns - width) / 2),
    border = 'rounded',
    title = ' ' .. (state.last and state.last.cmd or 'output') .. '  (q to close) ',
    title_pos = 'center',
    hide = false,
  }
end

-- Each run gets a fresh terminal in a hidden float (so the terminal is the
-- float's size); M.open shows it when the run finishes. The buffer outlives
-- the float, so <leader>to can bring it back until the next run replaces it.
local function run(cmd, dir)
  state.last = { cmd = cmd, dir = dir }
  vim.cmd 'silent! wall'

  local origin = vim.api.nvim_get_current_win()
  local old = state.buf
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = 'hide'
  state.buf = buf

  local config = float_config()
  config.hide = true
  state.win = vim.api.nvim_open_win(buf, true, config)
  vim.fn.jobstart(cmd, {
    term = true,
    cwd = dir,
    on_exit = function(_, code)
      vim.schedule(function()
        -- An invalid buffer means a newer run replaced this one.
        if vim.api.nvim_buf_is_valid(buf) then
          local icon = code == 0 and '✓ ' or '✗ '
          vim.notify(icon .. summarize(buf, code), code == 0 and vim.log.levels.INFO or vim.log.levels.ERROR, { title = cmd })
          M.open()
        end
      end)
    end,
  })
  vim.keymap.set('n', 'q', M.close, { buffer = buf, desc = 'Close test results' })
  vim.api.nvim_set_current_win(origin)

  if old and old ~= buf and vim.api.nvim_buf_is_valid(old) then
    vim.api.nvim_buf_delete(old, { force = true })
  end
end

-- Show the latest output in the float, from the top.
function M.open()
  if not (state.buf and vim.api.nvim_buf_is_valid(state.buf)) then
    return vim.notify('nothing has run yet', vim.log.levels.WARN)
  end
  if state.win and vim.api.nvim_win_is_valid(state.win) then
    vim.api.nvim_win_set_config(state.win, float_config()) -- unhides it, sized to the editor now
    vim.api.nvim_set_current_win(state.win)
  else
    state.win = vim.api.nvim_open_win(state.buf, true, float_config())
  end
  vim.cmd 'normal! gg'
end

function M.close()
  if state.win and vim.api.nvim_win_is_valid(state.win) then
    vim.api.nvim_win_close(state.win, true)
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
  if rel:match '_test%.exs$' then
    local cmd = 'mix test ' .. rel .. ':' .. vim.fn.line '.'
    state.nearest[rel] = cmd
    return run(cmd, dir)
  end
  local file = test_file(rel)
  if not file then
    return vim.notify('no test file for ' .. rel, vim.log.levels.WARN)
  end
  if state.nearest[file] then
    return run(state.nearest[file], dir)
  end
  vim.notify('no test picked yet: running ' .. file .. ' (use <leader>tn on a test there to narrow)', vim.log.levels.INFO)
  run('mix test ' .. file, dir)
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
  map('<leader>to', M.open, '[T]est [O]utput (float)')
  map('<leader>tq', M.close, '[T]est output: [Q]uit')
  map('<leader>a', M.alternate, '[A]lternate lib/test file')
end

return M
