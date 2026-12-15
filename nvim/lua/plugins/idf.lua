-- `<C-e>b` / `<C-e>f` / `<C-e>m` / `<C-e>a` / `<C-e>x` / `<leader>em` run in a
-- dedicated Herdr (or tmux) sibling pane that does not inherit nvim's env, so
-- each command activates `~/.espressif/tools/activate_idf_*.sh` when needed.
--
-- `idf.py build` (<C-e>b) regenerates compile_commands.json for the GCC
-- toolchain, which breaks clangd (go-to-def, diagnostics, etc). Run <C-e>r
-- (:ESPReconfigure) once after a fresh clone or `idf.py set-target` to
-- regenerate it with IDF_TOOLCHAIN=clang. <C-e>i (:ESPInfo) checks whether
-- esp-clangd is found and which toolchain compile_commands.json uses.
local function find_idf_activate_script()
  local matches = vim.fn.glob(vim.fn.expand("$HOME/.espressif/tools/activate_idf_*.sh"), false, true)
  table.sort(matches)
  return matches[#matches]
end

-- `:ESPReconfigure`/`:ESPMenuconfig`/`:ESPInfo` spawn idf.py via Snacks/vim.env,
-- inheriting nvim's process env rather than a fresh interactive shell. Source
-- the activate script into nvim's env once, lazily, if IDF_PATH is missing.
local idf_env_ready = false

local function ensure_idf_env()
  if idf_env_ready or vim.env.IDF_PATH then
    idf_env_ready = true
    return
  end

  local activate_script = find_idf_activate_script()
  if not activate_script then
    return
  end

  -- Plain `env`, not `env -0`: nvim's system() swaps NUL and NL bytes in
  -- captured output, so a NUL-separated dump arrives as one giant unsplit
  -- blob here. Newline-separated is what actually survives the round trip.
  local out = vim.fn.system(". " .. vim.fn.shellescape(activate_script) .. " >/dev/null 2>&1 && env")
  if vim.v.shell_error ~= 0 then
    return
  end

  for _, line in ipairs(vim.split(out, "\n", { plain = true })) do
    local key, value = line:match("^([^=]+)=(.*)$")
    if key then
      vim.env[key] = value
    end
  end

  idf_env_ready = true
end

local IDF_PANE_LABEL = "esp-idf-build"

-- Component folders like `main/` and `components/*/` also contain a
-- `CMakeLists.txt`, and projects using `CMAKE_BINARY_DIR/sdkconfig` have no
-- root `sdkconfig`. Distinguish project roots from component directories so
-- builds and clangd do not anchor inside `main/`.
local function is_project_cmakelists(path)
  local fd = vim.uv.fs_open(path, "r", 438)
  if not fd then
    return false
  end
  local stat = vim.uv.fs_fstat(fd)
  local content = stat and vim.uv.fs_read(fd, math.min(stat.size, 8192), 0) or ""
  vim.uv.fs_close(fd)
  if content:find("idf_component_register", 1, true) then
    return false
  end
  return content:find("project.cmake", 1, true) ~= nil
      or content:match("^%s*project%s*%(") ~= nil
      or content:match("\n%s*project%s*%(") ~= nil
end

local function is_esp_project_dir(dir)
  if type(dir) ~= "string" or dir == "" then
    return false
  end
  if vim.uv.fs_stat(dir .. "/sdkconfig") or vim.uv.fs_stat(dir .. "/sdkconfig.defaults") then
    return true
  end
  if vim.uv.fs_stat(dir .. "/CMakeLists.txt") then
    return is_project_cmakelists(dir .. "/CMakeLists.txt")
  end
  return false
end

local function find_esp_project_root(bufnr, fallback_project_root)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  for _, client in ipairs(vim.lsp.get_clients({ name = "clangd", bufnr = bufnr })) do
    if client.root_dir and is_esp_project_dir(client.root_dir) then
      return client.root_dir
    end
  end

  local name = vim.api.nvim_buf_get_name(bufnr)
  local start = (name ~= "" and vim.fs.dirname(name)) or vim.fn.getcwd()
  if is_esp_project_dir(start) then
    return start
  end
  for dir in vim.fs.parents(start) do
    if is_esp_project_dir(dir) then
      return dir
    end
  end

  return fallback_project_root(bufnr)
end

local function build_pane_command(cmd, port, opts)
  local esp32 = require("esp32")
  local root = esp32.project_root()
  local cwd = root or vim.fn.getcwd()
  local idf_cmd = esp32.make_idf_command(cmd, port, opts)
  local activate_script = find_idf_activate_script()

  local parts = {
    "cd " .. vim.fn.shellescape(cwd),
  }
  if activate_script then
    table.insert(parts, "{ [ -n \"${IDF_PATH:-}\" ] || . " .. vim.fn.shellescape(activate_script) .. "; }")
  end
  table.insert(parts, idf_cmd)

  return table.concat(parts, " && "), cwd
end

-- Herdr pane integration: reuse one labeled pane in the current tab.
local herdr_dispatching = false

local function herdr_cli(args, on_done)
  local argv = vim.list_extend({ "herdr" }, args)
  vim.system(argv, { text = true }, function(res)
    vim.schedule(function()
      if res.code ~= 0 then
        local msg = (res.stderr and res.stderr ~= "") and res.stderr or (res.stdout or ("exit " .. res.code))
        on_done(nil, vim.trim(msg))
        return
      end

      local ok, decoded = pcall(vim.json.decode, res.stdout or "")
      if not ok or type(decoded) ~= "table" then
        on_done(nil, "invalid JSON from herdr " .. table.concat(args, " "))
        return
      end

      local result = type(decoded.result) == "table" and decoded.result or {}
      on_done(result, nil)
    end)
  end)
end

local function resolve_herdr_context(on_ctx)
  local ctx = {
    workspace_id = vim.env.HERDR_WORKSPACE_ID,
    tab_id = vim.env.HERDR_TAB_ID,
    pane_id = vim.env.HERDR_PANE_ID,
  }
  if ctx.workspace_id and ctx.workspace_id ~= ""
      and ctx.tab_id and ctx.tab_id ~= ""
      and ctx.pane_id and ctx.pane_id ~= "" then
    on_ctx(ctx, nil)
    return
  end

  herdr_cli({ "pane", "current", "--current" }, function(result, err)
    if err then
      on_ctx(nil, err)
      return
    end
    local pane = type(result.pane) == "table" and result.pane or {}
    if type(pane.workspace_id) ~= "string"
        or type(pane.tab_id) ~= "string"
        or type(pane.pane_id) ~= "string" then
      on_ctx(nil, "could not resolve current Herdr pane context")
      return
    end
    on_ctx({
      workspace_id = pane.workspace_id,
      tab_id = pane.tab_id,
      pane_id = pane.pane_id,
    }, nil)
  end)
end

local function find_herdr_idf_pane(workspace_id, tab_id, on_found)
  herdr_cli({ "pane", "list", "--workspace", workspace_id }, function(result, err)
    if err then
      on_found(nil, err)
      return
    end
    local panes = type(result.panes) == "table" and result.panes or {}
    for _, pane in ipairs(panes) do
      if type(pane) == "table" and pane.tab_id == tab_id and pane.label == IDF_PANE_LABEL then
        on_found(pane.pane_id, nil)
        return
      end
    end
    on_found(nil, nil)
  end)
end

local function inspect_foreground_state(process_info)
  if type(process_info) ~= "table" then
    return false, false
  end
  local shell_pid = process_info.shell_pid
  local procs = type(process_info.foreground_processes) == "table" and process_info.foreground_processes or {}
  local has_child = false
  local has_monitor = false

  for _, proc in ipairs(procs) do
    if type(proc) == "table" and proc.pid ~= shell_pid then
      has_child = true
      local name = (type(proc.name) == "string" and proc.name or ""):lower()
      local cmdline = (type(proc.cmdline) == "string" and proc.cmdline or ""):lower()
      if name:find("idf_monitor", 1, true)
          or cmdline:find("idf_monitor", 1, true)
          or cmdline:find("idf%.py.*monitor") then
        has_monitor = true
      end
    end
  end

  return has_child, has_monitor
end

local function wait_for_pane_idle(pane_id, attempts_left, sent_ctrl_c, on_ready)
  if attempts_left <= 0 then
    on_ready()
    return
  end

  vim.defer_fn(function()
    herdr_cli({ "pane", "process-info", "--pane", pane_id }, function(result, err)
      if err then
        on_ready()
        return
      end
      local has_child = inspect_foreground_state(result.process_info)
      if not has_child then
        on_ready()
        return
      end
      if not sent_ctrl_c and attempts_left <= 6 then
        herdr_cli({ "pane", "send-keys", pane_id, "ctrl+c" }, function()
          wait_for_pane_idle(pane_id, attempts_left - 1, true, on_ready)
        end)
        return
      end
      wait_for_pane_idle(pane_id, attempts_left - 1, sent_ctrl_c, on_ready)
    end)
  end, 80)
end

local function interrupt_herdr_pane(pane_id, on_ready)
  herdr_cli({ "pane", "process-info", "--pane", pane_id }, function(result, err)
    if err then
      on_ready()
      return
    end

    local has_child, has_monitor = inspect_foreground_state(result.process_info)
    if not has_child then
      on_ready()
      return
    end

    if has_monitor then
      -- idf_monitor ignores Ctrl+C for exit; Ctrl+] (0x1d) exits cleanly.
      herdr_cli({ "pane", "send-text", pane_id, "\x1d" }, function()
        wait_for_pane_idle(pane_id, 12, false, on_ready)
      end)
      return
    end

    herdr_cli({ "pane", "send-keys", pane_id, "ctrl+c" }, function()
      wait_for_pane_idle(pane_id, 12, true, on_ready)
    end)
  end)
end

local function focus_herdr_pane(pane_id, on_done)
  local sock_path = vim.env.HERDR_SOCKET_PATH
  if not sock_path or sock_path == "" then
    sock_path = vim.fn.expand("$HOME/.config/herdr/herdr.sock")
  end

  local pipe = vim.uv.new_pipe(false)
  if not pipe then
    if on_done then
      on_done()
    end
    return
  end

  local finished = false
  local function finish()
    if finished then
      return
    end
    finished = true
    if not pipe:is_closing() then
      pipe:close()
    end
    if on_done then
      vim.schedule(on_done)
    end
  end

  pipe:connect(sock_path, function(err)
    if err then
      finish()
      return
    end
    local payload = vim.json.encode({
      id = "nvim-focus",
      method = "pane.focus",
      params = { pane_id = pane_id },
    }) .. "\n"
    pipe:write(payload, function()
      pipe:read_start(function()
        finish()
      end)
    end)
  end)

  vim.defer_fn(finish, 300)
end

local function create_herdr_idf_pane(current_pane_id, cwd, focus, on_created)
  herdr_cli({
    "pane",
    "split",
    "--pane",
    current_pane_id,
    "--direction",
    "down",
    "--ratio",
    "0.7",
    "--cwd",
    cwd,
    focus and "--focus" or "--no-focus",
  }, function(result, err)
    if err then
      on_created(nil, err)
      return
    end
    local pane_id = type(result.pane) == "table" and result.pane.pane_id or nil
    if type(pane_id) ~= "string" or pane_id == "" then
      on_created(nil, "herdr pane split returned no pane_id")
      return
    end
    herdr_cli({ "pane", "rename", pane_id, IDF_PANE_LABEL }, function(_, rename_err)
      if rename_err then
        vim.notify("[ESP32] Failed to label Herdr pane: " .. rename_err, vim.log.levels.WARN)
      end
      on_created(pane_id, nil)
    end)
  end)
end

local function run_in_herdr_pane(command, cwd, opts)
  local focus = opts and opts.focus == true
  if herdr_dispatching then
    vim.notify("[ESP32] Herdr pane dispatch already in progress.", vim.log.levels.WARN)
    return
  end
  herdr_dispatching = true

  local function finish_error(err)
    herdr_dispatching = false
    vim.notify("[ESP32] Herdr error: " .. tostring(err), vim.log.levels.ERROR)
  end

  local function dispatch(pane_id)
    herdr_cli({ "pane", "run", pane_id, command }, function(_, err)
      herdr_dispatching = false
      if err then
        vim.notify("[ESP32] Failed to run command in Herdr pane: " .. err, vim.log.levels.ERROR)
      end
    end)
  end

  resolve_herdr_context(function(ctx, ctx_err)
    if ctx_err then
      finish_error(ctx_err)
      return
    end

    find_herdr_idf_pane(ctx.workspace_id, ctx.tab_id, function(existing_id, list_err)
      if list_err then
        finish_error(list_err)
        return
      end

      if existing_id then
        interrupt_herdr_pane(existing_id, function()
          if focus then
            focus_herdr_pane(existing_id, function()
              dispatch(existing_id)
            end)
          else
            dispatch(existing_id)
          end
        end)
        return
      end

      create_herdr_idf_pane(ctx.pane_id, cwd, focus, function(new_id, split_err)
        if split_err then
          finish_error(split_err)
          return
        end
        dispatch(new_id)
      end)
    end)
  end)
end

-- Tmux fallback: reuse one labeled pane across window switches.
local function find_idf_build_pane()
  local out = vim.fn.system("tmux list-panes -s -F '#{pane_id} #{window_id} #{pane_title}'") .. "\n"
  for pane_id, window_id, title in out:gmatch("(%S+) (%S+) (.-)\n") do
    if title == IDF_PANE_LABEL then
      return pane_id, window_id
    end
  end
  return nil
end

local function run_in_idf_build_pane(command)
  local pane_id, window_id = find_idf_build_pane()
  if pane_id then
    vim.fn.system(string.format("tmux select-window -t %s", window_id))
  else
    pane_id = vim.fn.system("tmux split-window -P -F '#{pane_id}'"):gsub("%s+$", "")
    vim.fn.system(string.format("tmux select-pane -t %s -T %s", pane_id, IDF_PANE_LABEL))
  end
  vim.fn.system(string.format("tmux send-keys -t %s C-c", pane_id))
  vim.fn.system(string.format("tmux send-keys -t %s %s Enter", pane_id, vim.fn.shellescape(command)))
  vim.fn.system(string.format("tmux select-pane -t %s", pane_id))
end

local HERDR_ROUTED_COMMANDS = {
  build = { include_port = false, focus = true },
  flash = { include_port = true, focus = false },
  monitor = { include_port = true, focus = false },
  ["flash monitor"] = { include_port = true, focus = false },
  clean = { include_port = false, focus = false },
}

local function run_esp_command(cmd, port, opts, fallback_command)
  if vim.env.TMUX and vim.env.TMUX ~= "" then
    local command = build_pane_command(cmd, port, opts)
    run_in_idf_build_pane(command)
    return
  end

  if vim.env.HERDR_ENV == "1" and vim.fn.executable("herdr") == 1 then
    local command, cwd = build_pane_command(cmd, port, opts)
    run_in_herdr_pane(command, cwd, opts)
    return
  end

  ensure_idf_env()
  fallback_command(cmd, port)
end

local function pick_and_run_esp_command(cmd, fallback_command)
  local esp32 = require("esp32")
  local Snacks = require("snacks")

  Snacks.picker.pick({
    prompt = "Select ESP32 port",
    ui_select = true,
    focus = "list",
    finder = esp32.list_ports,
    layout = {
      layout = {
        box = "horizontal",
        width = 0.2,
        height = 0.2,
        {
          box = "vertical",
          border = "single",
          title = "USB Serial Ports",
          { win = "input", height = 1, border = "bottom" },
          { win = "list", border = "none" },
        },
      },
    },
    format = function(item)
      local a = Snacks.picker.util.align
      return { { a(item.port, 20, { align = "left" }) } }
    end,
    confirm = function(picker, item)
      picker:close()
      if not item then
        return
      end
      esp32.state.last_port = item.port
      run_esp_command(cmd, item.port, { include_port = true }, fallback_command)
    end,
  })
end

return {
  {
    "Aietes/esp32.nvim",
    cmd = { "ESPBuild", "ESPReconfigure", "ESPInfo", "ESPSetTarget" },
    opts = {
      -- custom build dir
      build_dir = "build",
    },
    config = function(_, opts)
      local esp32 = require("esp32")
      esp32.setup(opts)

      local orig_command = esp32.command
      local orig_set_target = esp32.set_target
      local orig_project_root = esp32.project_root

      esp32.project_root = function(bufnr)
        return find_esp_project_root(bufnr, orig_project_root)
      end

      -- Route build/flash/monitor/clean through Herdr (or tmux) across both
      -- custom <C-e>* maps, :ESPBuild, and esp32.nvim's default <leader>R* maps.
      esp32.command = function(cmd, port)
        local route_opts = HERDR_ROUTED_COMMANDS[cmd]
        if route_opts ~= nil then
          run_esp_command(cmd, port, route_opts, orig_command)
          return
        end
        ensure_idf_env()
        orig_command(cmd, port)
      end

      esp32.pick = function(cmd)
        pick_and_run_esp_command(cmd, orig_command)
      end

      esp32.set_target = function()
        ensure_idf_env()
        orig_set_target()
      end
    end,
    keys = {
      {
        "<leader>em",
        function()
          require("esp32").pick("monitor")
        end,
        desc = "ESP32: Pick & Monitor",
      },
      {
        "<C-e>b",
        function()
          require("esp32").command("build")
        end,
        desc = "IDF: Build Project",
      },
      {
        "<C-e>r",
        function()
          ensure_idf_env()
          require("esp32").reconfigure()
        end,
        desc = "IDF: Reconfigure (regen compile_commands.json p/ clangd)",
      },
      {
        "<C-e>f",
        function()
          require("esp32").command("flash")
        end,
        desc = "IDF: Flash Project",
      },
      {
        "<C-e>m",
        function()
          require("esp32").command("monitor")
        end,
        desc = "IDF: Monitor Device",
      },
      {
        "<C-e>a",
        function()
          require("esp32").command("flash monitor")
        end,
        desc = "IDF: Flash & Monitor",
      },
      {
        "<C-e>c",
        function()
          require("esp32").command("menuconfig")
        end,
        desc = "IDF: Menuconfig",
      },
      {
        "<C-e>x",
        function()
          require("esp32").command("clean")
        end,
        desc = "IDF: Clean Project",
      },
      {
        "<C-e>i",
        function()
          ensure_idf_env()
          require("esp32").info()
        end,
        desc = "IDF: Info (diagnóstico esp-clangd / compile_commands.json)",
      },
    },
  },
  {
    "neovim/nvim-lspconfig",
    opts = function(_, opts)
      local esp32 = require("esp32")
      opts.servers = opts.servers or {}
      opts.servers.clangd = esp32.lsp_config()
      return opts
    end,
  },
}
