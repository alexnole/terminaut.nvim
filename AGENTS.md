# Agent Cheat Sheet

Terminaut keeps terminal sessions available in a switchable Neovim panel. It
requires Neovim 0.11.0 or newer. Runtime code is under `lua/terminaut/`, the
plugin entry point is `plugin/terminaut.lua`, and tests are under `tests/`.

## Everyday Commands

- `./scripts/test` runs the full `mini.test` suite through the Lazy.nvim test
  harness. Pass a spec path to run that file, for example:
  `./scripts/test tests/config_spec.lua`.
- `stylua lua plugin tests` formats Lua files; `stylua --check lua plugin tests`
  checks formatting without changing files.
- `selene lua plugin tests` lints Lua files using the repository's `selene.toml`
  and `vim.yml`.
- `git diff --check` checks the patch for whitespace errors.
- Read a Neovim help topic and print its surrounding text from the CLI:

  ```sh
  nvim --headless '+lua vim.cmd.help("nvim_buf_set_extmark"); print(table.concat(vim.api.nvim_buf_get_lines(0, vim.fn.line(".") - 1, vim.fn.line(".") + 50, false), "\n"))' +qa
  ```

## Adding Features

- Add or change defaults and validation in `lua/terminaut/config.lua`; update
  the corresponding public types in `lua/terminaut/types.lua`.
- Implement terminal operations and state changes in
  `lua/terminaut/terminals.lua`. Extend UI behavior in `lua/terminaut/panel.lua`;
  keep it presenting model state rather than owning terminal state.
- Add Ex commands in `lua/terminaut/commands.lua` and terminal mappings in
  `lua/terminaut/keys.lua`.
- Change shell discovery in `lua/terminaut/profiles.lua` and process detection
  in `lua/terminaut/processes.lua`; `process_tracker.lua` schedules name updates.
- Keep code simple and idiomatic, compose existing modules, and prefer native
  Neovim APIs. Avoid extra layers or dependencies without a concrete need.
- Use precise LuaLS annotations and descriptive names. Keep comments in
  English and explain non-obvious behavior or decisions rather than
  restating code.
- When changing public options, signatures, or behavior, update
  `lua/terminaut/types.lua` and the relevant `README.md` API, configuration, or
  usage documentation.

## Writing Tests

- Tests use `mini.test` specs with `luassert` assertions (`assert.are.equal`,
  `assert.same`, `assert.is_true`, and related helpers). Specs use `describe`,
  `it`, and `before_each`; `for` loops cover related cases inline rather than
  using a separate parameterized-test convention.
- `tests/config_spec.lua` is a compact example; `tests/terminals_spec.lua`,
  `tests/panel_spec.lua`, `tests/commands_spec.lua`, and
  `tests/processes_spec.lua` cover their corresponding behavior.
- Use `tests/support.lua` helpers to clean up terminals and locate sidebar
  windows. Most suites call `Support.cleanup()` from `before_each`.
- If replacing Neovim APIs or module functions, save and restore the originals;
  follow the explicit `rawset` restoration patterns in `tests/panel_spec.lua`
  and `tests/terminals_spec.lua`. There is no shared `after_each` convention.
- Close terminal jobs, buffers, windows, RPC channels, and temporary sockets
  created by a test. See `with_terminal()` in `tests/panel_spec.lua` for
  subprocess cleanup.
- Some panel integration tests require a Unix PTY and explicitly skip on
  Windows. Headless tests do not verify every interactive UI behavior or every
  platform; distinguish those from behavior exercised by the tests.

## Things to Watch

- Terminal creation is transactional: if setup fails after allocating a buffer
  or starting a job, roll back those resources and leave existing model state
  unchanged. Cleanup paths should tolerate already-closed resources.
- Async callbacks can arrive after a terminal exits, closes, or a newer request
  supersedes them. Check that the terminal/request is still current before
  applying results or refreshing the UI.
- `toggle()` and `focus()` reuse terminals by command, normalized working
  directory, environment, and count. A command string (run through the shell)
  and a list of arguments (run directly) are distinct identities; name, icon,
  and insert/close options are not identity fields.
- Keep terminal state in the model and let the panel render it. Avoid circular
  module dependencies; `init.lua` wires the model callbacks to the panel.
- Preserve compatibility with Neovim >= 0.11.0. Check APIs against that
  minimum; documented availability is not the same as compatibility verified
  by running tests.
- Process discovery and shell profiles vary by operating system. Do not infer
  cross-platform behavior from a single host's test run; process-name detection
  can depend on OS facilities and installed shells.
- Do not modify `.github/`, add runtime dependencies, change repository
  metadata, create commits, or push changes unless explicitly requested.
  Preserve existing user changes and avoid unrelated edits.

## Useful Paths

- Public API and model-to-panel wiring: `lua/terminaut/init.lua`
- Terminal lifecycle and state: `lua/terminaut/terminals.lua`
- Panel UI: `lua/terminaut/panel.lua`
- Configuration and public LuaLS types: `lua/terminaut/config.lua`,
  `lua/terminaut/types.lua`
- Commands, mappings, profiles, and process tracking: `lua/terminaut/commands.lua`,
  `lua/terminaut/keys.lua`, `lua/terminaut/profiles.lua`,
  `lua/terminaut/processes.lua`, `lua/terminaut/process_tracker.lua`
- Test runner and helpers: `scripts/test`, `tests/minit.lua`, `tests/support.lua`
- Feature specs: `tests/`
- User documentation: `README.md`
