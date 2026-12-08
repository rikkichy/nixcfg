local config_dir = vim.fn.stdpath("config")
local path = config_dir .. "/matugen.json"

local function apply(strict)
  local file, err, code = io.open(path)
  if not file then
    if code == 2 then
      if strict then vim.cmd.colorscheme("default") end
      return
    end
    if strict then error(err) end
    return
  end

  local text = file:read(2048)
  file:close()
  if not text or #text >= 2048 then
    if strict then error("Empty or oversized Matugen palette: " .. path) end
    return
  end

  local ok, data = pcall(vim.json.decode, text)
  if not ok or type(data) ~= "table" or (data.mode ~= "dark" and data.mode ~= "light") or type(data.palette) ~= "table" then
    if strict then error("Invalid Matugen palette: " .. path) end
    return
  end

  require("mini.base16").setup({ palette = data.palette })
  vim.o.background = data.mode
  vim.g.colors_name = "matugen"
end

apply(true)

if not _G._nixcfg_matugen_watcher and vim.uv and vim.uv.new_fs_event then
  local watcher = vim.uv.new_fs_event()
  local timer = vim.uv.new_timer()
  if watcher and timer then
    local started = pcall(watcher.start, watcher, config_dir, {}, function(err, fname)
      if err then return end
      if fname and fname ~= "matugen.json" then return end
      timer:stop()
      timer:start(100, 0, vim.schedule_wrap(function()
        if vim.g.colors_name == "matugen" then
          pcall(apply, false)
        end
      end))
    end)
    if started then
      _G._nixcfg_matugen_watcher = watcher
      vim.api.nvim_create_autocmd("VimLeavePre", {
        once = true,
        callback = function()
          pcall(timer.stop, timer)
          pcall(timer.close, timer)
          pcall(watcher.stop, watcher)
          pcall(watcher.close, watcher)
        end,
      })
    else
      pcall(timer.close, timer)
      pcall(watcher.close, watcher)
    end
  end
end
