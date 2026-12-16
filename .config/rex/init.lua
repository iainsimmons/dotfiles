-- kitty cmd+ keybinds, ported from the tmux prefix sequences they sent
local TERMINAL = "com.superlogical.terminal"
local SHELL = "com.superlogical.terminal.shell"

local function foreground(ctx)
  local p = rex.block.call(TERMINAL, "process", { block_id = ctx.block_id })
  return p and p.foreground or nil
end

local function is_vim(ctx)
  local fg = foreground(ctx)
  if not fg or not fg.name then
    return false
  end
  local name = (fg.name:gsub("diff$", ""):gsub("^g", ""))
  return name == "view" or name:match("^n?vim?x?$") ~= nil
end

local function pane_cwd(ctx)
  local fg = foreground(ctx)
  return fg and fg.cwd or os.getenv("HOME")
end

-- Escape as CSI-u: a bare \27 followed by a key is read by Neovim as Alt+key.
local ESC = "\27[27u"

local function vim_action(name, title, keys)
  rex.action({
    name = name,
    title = title,
    run = function(ctx)
      if not is_vim(ctx) then
        return
      end
      rex.block.call(TERMINAL, "write", { block_id = ctx.block_id, data = keys })
    end,
  })
end

local REX_CLI = "/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"

local function window_action(name, title, program)
  rex.action({
    name = name,
    title = title,
    run = function(ctx)
      local w, err = rex.session.new_window({
        focus = true,
        window_label = program,
        layout = rex.layout.block({
          flavor = SHELL,
          options = {
            command = { "/opt/homebrew/bin/fish", "-l", "-i", "-c", "exec " .. program },
            cwd = pane_cwd(ctx),
          },
        }),
      })
      if err ~= nil then
        error(err, 0)
      end
      rex.session.focus_block({ block_id = w.block_ids[1] })
      rex.client.queue("session.select", { session_id = ctx.session_id, window_id = w.window_id })
      -- The client may not know the window yet when the queued select runs; retry once it does.
      rex.exec.start({
        "/bin/sh",
        "-c",
        'sleep 0.3; exec "$0" do session.select session_id="$1" window_id="$2"',
        REX_CLI,
        ctx.session_id,
        w.window_id,
      }, { detach = true, stdout = false, stderr = false })
    end,
  })
end

vim_action("nvim_save", "Neovim: Save Current Buffer", ESC .. ESC .. ":w\r")
vim_action("nvim_smart_picker", "Neovim: Smart Picker", ESC .. " ,")
vim_action("nvim_buffer_close", "Neovim: Close Buffer", ESC .. ":bd\r")
vim_action("nvim_buffer_force_close", "Neovim: Close Buffer Without Saving", ESC .. ":bd!\r")

window_action("lazygit_window", "Lazygit in New Window", "lazygit")
window_action("yazi_window", "Yazi in New Window", "yazi")

local SESH = os.getenv("HOME") .. "/.local/share/mise/installs/github-joshmedeski-sesh/latest/sesh"
local SESH_PATH = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:" .. REX_CLI:match("^(.*)/[^/]*$")

local function run_sesh(ctx, args)
  local r = rex.exec({ SESH, unpack(args) }, {
    env = {
      HOME = os.getenv("HOME"),
      PATH = SESH_PATH,
      REX_BLOCK = ctx.block_id or "rex",
      SESH_REX_CLIENT = ctx.client_id or "",
    },
    timeout = 10,
  })
  if r == nil or not r.ok then
    error(r and r.stderr or ("sesh " .. args[1] .. " failed"), 0)
  end
  return r.stdout
end

local function sesh_popup(ctx, args, bounds)
  local view, err = rex.session.view({})
  if not view then
    error(err, 0)
  end
  local r
  r, err = rex.session.new_layer({
    window_id = view.active_window_id,
    bounds = bounds,
    focus = true,
    layout = rex.layout.block({
      flavor = SHELL,
      options = {
        command = { "env", "PATH=" .. SESH_PATH, "SESH_REX_CLIENT=" .. (ctx.client_id or ""), SESH, unpack(args) },
        shell = "none",
        cwd = os.getenv("HOME"),
      },
    }),
  })
  if not r then
    error(err, 0)
  end
end

rex.action({
  name = "sesh_pick",
  title = "Sesh Picker",
  category = "Sessions",
  run = function(ctx)
    sesh_popup(ctx, { "picker" }, { 0.2, 0.15, 0.6, 0.55 })
  end,
})

rex.action({
  name = "sesh_url",
  title = "Sesh Open URLs",
  category = "Sessions",
  run = function(ctx)
    if run_sesh(ctx, { "url", "--list" }):match("^%s*$") then
      error("No URLs in this pane", 0)
    end
    sesh_popup(ctx, { "url" }, { 0.25, 0.1, 0.5, 0.8 })
  end,
})

rex.action({
  name = "sesh_last",
  title = "Sesh Last Session",
  category = "Sessions",
  run = function(ctx)
    run_sesh(ctx, { "last" })
  end,
})

rex.bind("cmd+shift+r", "client.config.reload")
rex.bind("cmd+s", "nvim_save")
rex.bind("cmd+p", "nvim_smart_picker")
rex.bind("cmd+b", "nvim_buffer_close")
rex.bind("cmd+shift+b", "nvim_buffer_force_close")
rex.bind("cmd+g", "lazygit_window")
rex.bind("cmd+y", "yazi_window")
rex.bind("cmd+j", "sesh_pick")
rex.bind("cmd+[KeyO]", "sesh_url")
rex.bind("cmd+[KeyL]", "sesh_last")
