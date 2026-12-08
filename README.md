English | [Korean](README.ko.md)

# tmux-oil.nvim

![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)
![Neovim >= 0.10](https://img.shields.io/badge/Neovim-%E2%89%A5%200.10-57A143.svg?logo=neovim&logoColor=white)

**Edit your tmux windows like text.** One line per window, sessions as headers, `:w` applies.

![demo](demo/demo.gif)

## Why

[oil.nvim](https://github.com/stevearc/oil.nvim) turns a directory into a buffer: you edit text, and the file system follows. tmux-oil.nvim applies the same model to tmux windows. The buffer is the desired state, and `:w` reconciles tmux with it after showing you every action. A line's identity is a hidden `@id` anchor, not its name, so names can contain anything. There are no heuristics: a line with its anchor is that window, a line without one is a new window, and a missing line is a kill.

## Features

- Rename a window by editing its line
- Reorder windows with `ddp`
- Move a window to another session by moving its line under that session's header
- Kill a window with `dd`
- Create a window by typing a new line
- Create a session with a line ending in `/`, windows typed or moved under it go in
- An empty name keeps tmux `automatic-rename` on
- oil-style confirmation that lists every action before anything runs
- Windows created outside the buffer are never killed
- Program icons taken from the active pane
- The cursor lands on your current window
- Follow-cursor live preview in the popup (on by default)
- Optional per-window state chip (e.g. agent status from a pane option)

## Requirements

- Neovim ≥ 0.10
- tmux ≥ 3.3
- A Nerd Font (optional, for icons; see [Icons](#icons))
- `python3` (only for the popup launcher)

No Lua dependencies. [nvim-web-devicons](https://github.com/nvim-tree/nvim-web-devicons) is used for icon colours when present.

## Installation

[lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{ "minhyeoky/tmux-oil.nvim", opts = {} }
```

### tmux popup

The popup is sized to its content (sessions, windows, longest line), clamped to the client. `display-popup` takes its size at launch, so `bin/tmux-oil-popup` computes it before nvim starts:

```tmux
bind s run-shell "~/.local/share/nvim/lazy/tmux-oil.nvim/bin/tmux-oil-popup"
```

The path is lazy.nvim's default install dir; with another plugin manager, point it at the plugin's `bin/tmux-oil-popup`. `prefix s` replaces tmux's built-in session chooser (`choose-tree`); pick another key if you want to keep it.

Border and title are `display-popup` flags, passed through:

```tmux
bind s run-shell "~/.local/share/nvim/lazy/tmux-oil.nvim/bin/tmux-oil-popup --border rounded --border-style 'fg=#665c54' --title ''"
```

`--border` takes `single`, `rounded`, `double`, `heavy`, `simple`, `padded` or `none`; without it tmux's `popup-border-lines` option applies. `--title ''` drops the title from the top edge.

Fixed size instead:

```tmux
bind T display-popup -E -w 80% -h 80% "nvim -c 'lua require(\"tmux-oil\").open({ popup = true })'"
```

## Usage

Open the buffer with:

- `:TmuxOil`
- a mapping of your own, for example `vim.keymap.set("n", "<leader>tw", "<cmd>TmuxOil<cr>")`
- `prefix s` in tmux, using the popup binding above

The only editable text is the window or session **name**. Everything else (index, icon, title, pane count, state) is virtual text. At open the cursor is on the window the client is on (needs `$TMUX`; otherwise line 1). `R` keeps the cursor on the same window, or the same line number if that window is gone.

### Keys (buffer-local)

| Key | Action |
|---|---|
| `<CR>` | switch to the window under the cursor (closes the popup) |
| `q` | close (asks if there are unsaved edits) |
| `R` | reload from tmux |
| `gc` | toggle cwd column |
| `gt` | copy the pane title into the name |
| `cc` `S` | clear the name and retype it (the window is kept) |
| `0` `^` `I` | go to / insert at the start of the name |
| `g?` | help |
| `:w` `:wq` `:x` | review and apply (`:wq`, `:x` then close) |

In the confirmation float: `y` `Y` `o` `O` accept; `n` `N` `c` `C` `q` `<Esc>` `<C-c>` cancel. An action too wide for the editor wraps; a float taller than the editor scrolls with `j` `k` `<C-e>` `<C-y>` `<C-d>` `<C-u>` `<Down>` `<Up>`.

### Edits

A line's identity is its hidden `$N` / `@N` anchor at the start of the line (leading spaces are ignored). Any edit that keeps it (`cw`, `cc`, `:s`, `ddp`) edits that window; deleting the whole line kills it; a line without an anchor creates a window.

| Edit | tmux command |
|---|---|
| Change a window's name | `rename-window` |
| Change a session's name | `rename-session` |
| Empty a window's name | `set-option -w automatic-rename on` |
| Move a line (`ddp`) | `move-window` (order) |
| Move a line under another session header | `move-window` (across sessions) |
| Delete a line (`dd`) | `kill-window` (`kill-session` for a session header) |
| Write a new line | `new-window` (without `-n` when the name is empty) |
| Write a line ending in `/` | `new-session` (windows below it are created or moved into it; no `:` or `.` in the name) |

### Follow cursor (popup only)

Moving the cursor onto a window line selects that window behind the popup, switching sessions when needed. Session lines do nothing. Set `follow_cursor = false` to keep the popup from moving the client.

![follow cursor](demo/follow.gif)

- `q`, `:q` and any other close without `<CR>` put the client back on the window the popup was opened from; `<CR>` keeps the selection.
- The windows follow passed through don't count as visits: `last-window` and `switch-client -l` select what they would after a plain jump from the origin (or, on close, what they selected before the popup opened, if tmux had one).
- `:w` that kills the followed window restores the origin first (skipped if the origin is killed too).
- After `:w` the cursor stays on its window, and the client follows that window into whatever session the `:w` moved it to.
- Ignored outside a popup, where selecting a window would leave nvim's own window.

### Agent state

`state_format` is a tmux format expanded once per window; a non-empty result is drawn as a chip after the window line's `●` / `⊞N` marks, if any, before the title (highlight `TmuxOilState`). It is display only: the buffer text stays `@N name`, so it is never edited or applied.

Anything that writes a pane option works as the source. For Claude Code, hooks in `~/.claude/settings.json`:

```json
{
  "hooks": {
    "UserPromptSubmit": [{ "hooks": [{ "type": "command", "command": "tmux set-option -p -t \"$TMUX_PANE\" @cc_state 🧠" }] }],
    "Notification":     [{ "hooks": [{ "type": "command", "command": "tmux set-option -p -t \"$TMUX_PANE\" @cc_state 🔔" }] }],
    "Stop":             [{ "hooks": [{ "type": "command", "command": "tmux set-option -p -t \"$TMUX_PANE\" @cc_state ✅" }] }],
    "SessionEnd":       [{ "hooks": [{ "type": "command", "command": "tmux set-option -pu -t \"$TMUX_PANE\" @cc_state" }] }]
  }
}
```

Then, in the plugin and the popup binding, the same format:

```lua
require("tmux-oil").setup({ state_format = "#{P:#{@cc_state}}" })  -- every pane's state, e.g. "🧠🔔"
```

```tmux
bind s run-shell "~/.local/share/nvim/lazy/tmux-oil.nvim/bin/tmux-oil-popup --state-format '##{P:##{@cc_state}}'"
```

- `run-shell` expands formats in its command, so the binding doubles every `#` (`##{…}`); the popup then receives the format itself.
- Set the option per pane (`-p`). A window (`-w`) or global (`-g`) value shows up in every pane that has none.
- A pane whose agent exited without `SessionEnd` (e.g. a crash) keeps its last state. To hide state in panes back at a shell prompt: `"#{P:#{?#{m:*sh,#{pane_current_command}},,#{@cc_state}}}"`.
- `#{E:@option}` uses a format stored in a tmux option, so the status line and tmux-oil can share one definition.

## Configuration

```lua
require("tmux-oil").setup({
  skip_confirm = false,   -- apply on :w without the confirmation float
  icons = true,           -- true (Nerd Font / devicons) | "ascii" | false
  icon_map = {},          -- command → "glyph" | { icon = "", hl = "Group" } | { key = "py" } (devicons key)
  show_cwd = false,       -- show the cwd column (toggle per buffer with gc)
  indent = 0,             -- spaces before a window's index; sessions are separated by a rule
  socket = nil,           -- tmux -L <socket>
  preview_delay = 40,     -- ms of insert-mode typing before marks and the preview redraw; normal-mode edits redraw at once; 0 = always immediately
  follow_cursor = true,   -- popup only: select the window under the cursor; cancel restores the origin
  follow_delay = 0,       -- ms the cursor must rest before following; 0 = on every line change
  state_format = nil,     -- tmux format shown after each window line, e.g. "#{P:#{@cc_state}}"; nil = off
})
```

## Icons

The icon follows the active pane's `pane_current_command` (exact match). Colours come from nvim-web-devicons when installed, otherwise `Special`.

| Command | Icon |
|---|---|
| `claude` `claude.exe` `codex` `opencode` `aider` `pi` `gemini` `amp` `goose` `crush` `copilot` | 󰚩 (`TmuxOilAgent`) |
| `zsh` `bash` `sh` `fish` | shell |
| `nvim` `vim` `vi` | vim |
| `python` `python3` `uv` `ipython` | py |
| `node` `bun` `deno` `npm` `pnpm` `yarn` | js |
| `go` / `cargo` `rustc` / `lua` | go / rs / lua |
| `git` `lazygit` `gh` `tig` | git |
| `docker` `docker-compose` `kubectl` `k9s` | Dockerfile |
| `make` `cmake` `ninja` | Makefile |
| `tail` `less` `journalctl` | log |
| `tmux` | tmux |
| `ssh` `mosh` | 󰣀 (`DiagnosticWarn`) |
| `htop` `btop` `top` | monitor (`Comment`) |

Fallback ladder:

- Any other command gets no icon; the column stays blank so names stay aligned.
- No Nerd Font: `icons = "ascii"` shows `ai`, `sh`, `vi`, `py`, `js`, `go`, `rs`, `lua`, `git`, `dk`, `mk`, `log`, `tm`, `ssh`, `top`.
- `icons = false` removes the icon column.

## How it works

1. **Read.** The plugin reads sessions and windows from tmux.
2. **Render.** Each object becomes a line that starts with a concealed anchor (`$N` / `@N`); index, icon, title, pane count and state are virtual text.
3. **Edit.** Anything goes; marks, a summary above the first line (`✗ 1 window will be killed · 2 kept`) and a preview of the pending action follow your edits.
4. **Parse.** On `:w` the buffer is parsed back into lines with anchors, lines without, and the sessions they sit under.
5. **Diff.** The result is compared against a fresh read of tmux, not the stale one shown, so windows created elsewhere meanwhile are never killed.
6. **Apply.** Actions run one at a time in a fixed order: rename → new → move → kill. Before moving windows out of a session, a placeholder window keeps that session alive (tmux destroys a session when its last window leaves) and is removed afterwards. The window running nvim is killed last.

If the tmux server restarted since the buffer was rendered, `:w` refuses and asks you to press `R`.

The buffer is not a file, so it stays out of ShaDa: the plugin adds `rtmux-oil://` to `'shada'` unless that option is empty (jumps and marks under that name are not stored), and the popup's nvim writes no ShaDa at all.

## Limitations

- Pane layout is not editable; the pane count is display only.
- Linked windows (one window in several sessions) are unsupported.
- `bin/tmux-oil-popup` measures names and titles as nvim draws them (East Asian widths, emoji wide, joiners and marks zero; it errs wide, never narrow) and hides a title equal to the host name, like the buffer does. It does not read your Lua config: with `show_cwd = true`, `indent > 2` or `ambiwidth=double` the popup may be a few columns too narrow (the buffer has `nowrap`, so long lines are cut, not wrapped). The popup is sized to the lines as rendered; a change-preview mark (`✎ rename`, `→ session`) takes its room from that line's title, which is cut with `…` while the mark shows.
- A name that itself looks like an anchor (`$9`, `@9x`) cannot be typed as a new window or session: the line is read as that id. A window name cannot end in `/`.
- The state chip is a snapshot taken on open, `R` and after `:w`; it does not update while the buffer is open.
- `state_format` is written twice, in the Lua config and as the popup's `--state-format`. Without the flag the popup is narrower by the chip and the title is cut first.
- tmux < 3.3 is not supported.

## Development

```sh
make test   # isolated tmux server: tmux -L tmux-oil-test
```

Tests never touch your default tmux server. The demos in `demo/` run against their own server (`tmux -L tmux-oil-demo`). `demo.gif` is a real terminal window, recorded still by still; `follow.gif` is recorded with [VHS](https://github.com/charmbracelet/vhs):

```sh
sh demo/record.sh      # demo/demo.gif and demo/demo.mp4 (macOS + Alacritty, see the script's header)
vhs demo/follow.tape   # demo/follow.gif
ffmpeg -y -ss 16.5 -i demo/demo.mp4 -frames:v 1 -vf "scale=-2:700,pad=1400:700:(ow-iw)/2:0:0x282828" demo/hero.png  # social preview
```

`demo/record.sh` shows the recording machine's own tmux look and Neovim config, with real programs in the windows; the two agent windows are stand-ins. Its header lists what is real and what it needs.

The VHS recording needs VHS (with ttyd and ffmpeg), zsh, JetBrainsMono Nerd Font, and reads gruvbox.nvim and nvim-web-devicons from `~/.local/share/nvim/lazy/` when they are there. `demo/setup.sh` links `demo/nvim/init.lua` into `~/.config/tmux-oil-demo/`.

## Related

- [oil.nvim](https://github.com/stevearc/oil.nvim): the file system version of this idea, and the inspiration.
- [asdf8601/tmux-oil.nvim](https://github.com/asdf8601/tmux-oil.nvim): a pane-per-line take on the same idea.
- [tmux-sessionizer](https://github.com/ThePrimeagen/tmux-sessionizer) and [sesh](https://github.com/joshmedeski/sesh): session switchers, for jumping rather than editing.

## License

[MIT](LICENSE)
