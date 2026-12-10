# trex

Herdr-style worktree and agent workspace manager for [Rex](https://www.superlogical.com/rex/docs), structured as a Premise Lua monorepo.

## Layout

- `libs/trex` — Lua 5.1 Rex plugin (`lua/trex/`, `tests/`)
- `apps/` — future CLI / daemon companions (if needed)
- `premise.yaml` & `mise.toml` — Premise workspace and lifecycle tasks

## Development

```sh
mise install
mise run '//...:build'
mise run '//...:test'
mise run '//...:lint'
mise run '//...:format:check'
```

### Local Rex install

```sh
mise run install:local
```

Then in `~/.config/rex/init.lua`:

```lua
require("trex").setup()
```
