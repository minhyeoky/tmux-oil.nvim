local tmux = require("tmux-oil.tmux")

local SOCK = "tmux-oil-test"

local function eq(a, b)
  assert(vim.deep_equal(a, b), vim.inspect(a) .. "\n  ~=\n" .. vim.inspect(b))
end

local function t(...)
  local out, err = tmux.run({ ... })
  assert(out, err)
  return out
end

local function cleanup()
  vim.system({ "tmux", "-L", SOCK, "kill-server" }):wait()
end

return {
  { "read() builds the state tree from an isolated server", function()
    tmux.socket = SOCK
    cleanup()
    local ok, err = pcall(function()
      t("-f", "/dev/null", "new-session", "-d", "-s", "alpha", "-n", "교정 | 집필", "-x", "80", "-y", "24")
      t("set-option", "-w", "-t", "alpha:0", "automatic-rename", "off")
      t("split-window", "-d", "-t", "alpha:0")
      t("new-window", "-d", "-t", "alpha:", "-n", "plain")
      t("set-option", "-w", "-t", "alpha:1", "automatic-rename", "off")
      t("new-session", "-d", "-s", "beta")
      t("set-option", "-w", "-t", "beta:0", "automatic-rename", "on")
      local st = assert(tmux.read())
      eq(#st.sessions, 2)
      local a, b = st.sessions[1], st.sessions[2]
      eq({ a.name, b.name }, { "alpha", "beta" })
      assert(a.id:match("^%$%d+$") and b.id:match("^%$%d+$"))
      eq(a.attached, false)
      eq(#a.windows, 2)
      local w1, w2, w3 = a.windows[1], a.windows[2], b.windows[1]
      eq(w1.name, "교정 | 집필")
      eq(w1.panes, 2)
      eq(w1.auto_rename, false)
      eq(w1.index, 0)
      eq(w2.name, "plain")
      eq(w2.index, 1)
      eq(w2.panes, 1)
      eq(w3.auto_rename, true)
      for _, w in ipairs({ w1, w2, w3 }) do
        assert(w.id:match("^@%d+$"), w.id)
        eq(st.by_id[w.id], w)
        assert(type(w.command) == "string" and w.command ~= "")
        assert(type(w.cwd) == "string" and w.cwd:sub(1, 1) == "/")
      end
      eq(st.host, t("display-message", "-p", "#{host}"))
      assert(st.host ~= "")
      eq(st.session_of[w1.id], a.id)
      eq(st.session_of[w3.id], b.id)
      eq(st.by_id[a.id], a)
    end)
    cleanup()
    tmux.socket = nil
    assert(ok, err)
  end },
  { "read() reports tmux errors when no server runs", function()
    tmux.socket = SOCK
    cleanup()
    local st, err = tmux.read()
    tmux.socket = nil
    assert(st == nil and type(err) == "string" and err ~= "")
  end },
  { "read() survives a cwd with a newline (record boundary needs the nonce)", function()
    tmux.socket = SOCK
    cleanup()
    local root = "/tmp/tmux-oil-nl-" .. vim.uv.os_getpid()
    local evil = root .. "/x\n$7 fake ignored"
    vim.fn.mkdir(evil, "p")
    local ok, err = pcall(function()
      t("-f", "/dev/null", "new-session", "-d", "-s", "alpha", "-x", "80", "-y", "24")
      t("new-window", "-d", "-t", "alpha:", "-c", evil)
      local st = assert(tmux.read())
      eq(#st.sessions, 1)
      eq(#st.sessions[1].windows, 2)
      local cwds = {}
      for _, w in ipairs(st.sessions[1].windows) do
        cwds[#cwds + 1] = w.cwd
      end
      assert(vim.tbl_contains(cwds, vim.uv.fs_realpath(evil)), vim.inspect(cwds))
    end)
    cleanup()
    vim.fn.delete(root, "rf")
    tmux.socket = nil
    assert(ok, err)
  end },
  { "read() errors on a forged record instead of dropping it", function()
    tmux.socket = SOCK
    cleanup()
    local root = "/tmp/tmux-oil-nl2-" .. vim.uv.os_getpid()
    local evil = root .. "/x\n$7\031fake\0310\031@7\0310\031w\0310\0311\031"
    vim.fn.mkdir(evil, "p")
    local ok, err = pcall(function()
      t("-f", "/dev/null", "new-session", "-d", "-s", "alpha", "-x", "80", "-y", "24")
      t("new-window", "-d", "-t", "alpha:", "-c", evil)
      local st, e = tmux.read()
      assert(st == nil and e == "unexpected list-windows output", vim.inspect({ st, e }))
    end)
    cleanup()
    vim.fn.delete(root, "rf")
    tmux.socket = nil
    assert(ok, err)
  end },
  { "read() rejects linked windows", function()
    tmux.socket = SOCK
    cleanup()
    local ok, err = pcall(function()
      t("-f", "/dev/null", "new-session", "-d", "-s", "alpha", "-x", "80", "-y", "24")
      t("new-session", "-d", "-s", "beta")
      t("link-window", "-s", "alpha:0", "-t", "beta:")
      local st, e = tmux.read()
      eq({ st, e }, { nil, "linked windows are not supported" })
    end)
    cleanup()
    tmux.socket = nil
    assert(ok, err)
  end },
  { "build_state errors on a record with the wrong field count", function()
    local st, e = tmux.build_state({ "a\31b" })
    eq({ st, e }, { nil, "unexpected list-windows output" })
  end },
  { "read() carries the server pid, stable across windows", function()
    tmux.socket = SOCK
    cleanup()
    local ok, err = pcall(function()
      t("-f", "/dev/null", "new-session", "-d", "-s", "alpha", "-x", "80", "-y", "24")
      local a = assert(tmux.read()).server_pid
      t("new-window", "-d", "-t", "alpha:")
      eq(assert(tmux.read()).server_pid, a)
      assert(a:match("^%d+$"))
    end)
    cleanup()
    tmux.socket = nil
    assert(ok, err)
  end },
  { "read(fmt) puts the expanded format on each window as .state", function()
    tmux.socket = SOCK
    cleanup()
    local ok, err = pcall(function()
      t("-f", "/dev/null", "new-session", "-d", "-s", "alpha", "-x", "80", "-y", "24")
      t("split-window", "-d", "-t", "alpha:0")
      t("split-window", "-d", "-t", "alpha:0")
      t("new-window", "-d", "-t", "alpha:")
      t("set-option", "-p", "-t", "alpha:0.0", "@cc_state", "🧠")
      t("set-option", "-p", "-t", "alpha:0.2", "@cc_state", "🔔")
      local st = assert(tmux.read("#{P:#{@cc_state}}"))
      local w0, w1 = st.sessions[1].windows[1], st.sessions[1].windows[2]
      eq(w0.panes, 3)
      -- P: order is tmux's; both states are there, nothing else
      assert(w0.state == "🧠🔔" or w0.state == "🔔🧠", vim.inspect(w0.state))
      eq(w1.state, "")
    end)
    cleanup()
    tmux.socket = nil
    assert(ok, err)
  end },
  { "read(fmt) survives \\x1f and newlines in a state value; other fields stay intact", function()
    tmux.socket = SOCK
    cleanup()
    local ok, err = pcall(function()
      t("-f", "/dev/null", "new-session", "-d", "-s", "alpha", "-n", "first", "-x", "80", "-y", "24")
      t("set-option", "-w", "-t", "alpha:0", "automatic-rename", "off")
      t("new-window", "-d", "-t", "alpha:", "-n", "second")
      t("set-option", "-w", "-t", "alpha:1", "automatic-rename", "off")
      local evil = "a\031b\nc\n$7\031fake\0310\031@7\031"
      t("set-option", "-p", "-t", "alpha:0.0", "@cc_state", evil)
      t("set-option", "-p", "-t", "alpha:1.0", "@cc_state", "ok")
      local plain = assert(tmux.read())
      local st, e, se = tmux.read("#{@cc_state}")
      assert(st and e == nil and se == nil, vim.inspect({ e, se }))
      eq(#st.sessions, 1)
      eq(#st.sessions[1].windows, 2)
      local w0, w1 = st.sessions[1].windows[1], st.sessions[1].windows[2]
      eq(w0.state, evil)
      eq(w1.state, "ok")
      for i, w in ipairs(plain.sessions[1].windows) do
        local s = st.sessions[1].windows[i]
        eq({ s.id, s.name, s.cwd, s.title, s.panes }, { w.id, w.name, w.cwd, w.title, w.panes })
      end
    end)
    cleanup()
    tmux.socket = nil
    assert(ok, err)
  end },
  { "read() without a format: no .state, still two tmux calls", function()
    tmux.socket = SOCK
    cleanup()
    local orig = tmux.run
    local ok, err = pcall(function()
      t("-f", "/dev/null", "new-session", "-d", "-s", "alpha", "-x", "80", "-y", "24")
      local n = 0
      tmux.run = function(args)
        n = n + 1
        return orig(args)
      end
      local st = assert(tmux.read())
      eq(n, 2)
      eq(st.sessions[1].windows[1].state, nil)
      n = 0
      assert(tmux.read("#{window_name}"))
      eq(n, 3)
    end)
    tmux.run = orig
    cleanup()
    tmux.socket = nil
    assert(ok, err)
  end },
  { "read(fmt): a failed state call keeps the state and reports the error third", function()
    tmux.socket = SOCK
    cleanup()
    local orig = tmux.run
    local ok, err = pcall(function()
      t("-f", "/dev/null", "new-session", "-d", "-s", "alpha", "-x", "80", "-y", "24")
      tmux.run = function(args)
        if args[1] == "list-windows" and args[4]:find("STATE", 1, true) then
          return nil, "boom"
        end
        return orig(args)
      end
      local st, e, se = tmux.read("STATE")
      assert(st and e == nil, vim.inspect({ st, e }))
      eq(se, "boom")
      eq(#st.sessions[1].windows, 1)
      eq(st.sessions[1].windows[1].state, nil)
    end)
    tmux.run = orig
    cleanup()
    tmux.socket = nil
    assert(ok, err)
  end },
}
