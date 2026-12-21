---@meta _

---@alias terminaut.Command string|string[]
---@alias terminaut.Environment table<string, string>
---@alias terminaut.KeyMode "n"|"t"
---@alias terminaut.KeyActionName "term_normal"|"hide"|"open_file"|"nav_h"|"nav_j"|"nav_k"|"nav_l"
---@alias terminaut.KeyAction terminaut.KeyActionName|fun(ctx:terminaut.KeyContext)
---@class terminaut.Config
---@field height? integer Panel height
---@field layout? "horizontal"|"float" Panel layout
---@field float? terminaut.FloatConfig Floating panel dimensions and border
---@field start_insert? boolean Enter terminal mode when creating a terminal
---@field auto_insert? boolean Enter terminal mode when focusing a running terminal
---@field auto_close? boolean Remove terminals when their process exits
---@field sidebar? terminaut.SidebarConfig
---@field shell? terminaut.Command Command used for new terminals
---@field profiles? terminaut.ShellProfile[] Additional shell profiles
---@field keys? table<string, terminaut.Key|false>

---@class terminaut.ConfigResolved: terminaut.Config
---@field shell terminaut.Command

---@alias terminaut.Layout "horizontal"|"float"
---@alias terminaut.SidebarPosition "left"|"right"

---@class terminaut.SidebarConfig
---@field position? terminaut.SidebarPosition
---@field width? integer

---@class terminaut.FloatConfig
---@field width? number Proportion below 1, otherwise an absolute cell width
---@field height? number Proportion below 1, otherwise an absolute cell height
---@field border? "none"|"single"|"double"|"rounded"|"solid"|"shadow"

---@class terminaut.ShellProfile
---@field name string Display name
---@field cmd? terminaut.Command Command to run
---@field path? terminaut.Command Executable path
---@field args? string[] Additional arguments
---@field env? terminaut.Environment Environment variables
---@field icon? string Nerd Font glyph for the profile

---@class terminaut.Key
---@field [1] string Key sequence
---@field [2] terminaut.KeyAction Action
---@field mode? ("n"|"t")|("n"|"t")[]
---@field expr? boolean
---@field desc? string
---@field silent? boolean
---@field nowait? boolean
---@field remap? boolean
---@field replace_keycodes? boolean

---@class terminaut.KeyContext
---@field id integer
---@field buf integer
---@field last_escape? integer

---@class terminaut.CreateOpts
---@field name? string Display name
---@field icon? string Nerd Font glyph displayed in the sidebar
---@field cwd? string Working directory
---@field env? terminaut.Environment Environment overrides
---@field count? integer Distinguishes terminals with the same command and options
---@field start_insert? boolean Overrides the global start_insert option
---@field auto_insert? boolean Overrides the global auto_insert option
---@field auto_close? boolean Overrides the global auto_close option

---@class terminaut.TerminalInfo
---@field id integer
---@field name string
---@field default_name? string
---@field auto_name? boolean
---@field icon? string
---@field buf integer
---@field job integer
---@field exited boolean
---@field status? integer
