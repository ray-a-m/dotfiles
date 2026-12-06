-- Omarchy 4 (Quattro) entry point. Hyprland loads this instead of
-- hyprland.conf; the Lua files here are the only Hyprland config (the
-- pre-Quattro .conf era is gone — hyprsunset.conf survives, unrelated).

-- Omarchy's bootstrap keeps path setup out of this user config.
dofile((os.getenv("OMARCHY_PATH") or "/usr/share/omarchy") .. "/default/hypr/bootstrap.lua")

-- Drop the preinstalled app/webapp bindings (HEY, X, WhatsApp, Herdr,
-- Omawrite, Spotify, ...). Several target programs deliberately not
-- installed on this machine; the keys they'd occupy are rebound below.
-- Core window-manager bindings stay on.
omarchy_preinstalled_bindings = false

-- Load Omarchy defaults.
require("default.hypr.omarchy")

-- One set of workspaces 1-10 for every monitor, in place of Omarchy's block
-- of ten for each. Directly after the defaults, before a reload can reconcile.
require("hypr.workspaces")

-- Personal overrides, loaded after the defaults so they win.
-- monitors.lua and local.lua are machine-local plain files in
-- ~/.config/hypr (seeded by install.sh); the rest are dotfiles symlinks.
require("hypr.monitors")
require("hypr.input")
require("hypr.bindings")
require("hypr.looknfeel")
require("hypr.autostart")
require("hypr.windows")

-- Toggle config flags dynamically.
require("default.hypr.toggles")

-- The toggles load after the files above, and a Glassy toggle (dock, bar,
-- windows) calls default/hypr/glass.lua, which sets its own blur: brightness
-- 0.75, 2 passes. Omarchy 4.6.0 turned the dock's on by itself, and every
-- translucent surface went darker. Load the look again, so it is the last
-- word on blur whatever the toggles do.
package.loaded["hypr.looknfeel"] = nil
require("hypr.looknfeel")

-- Default browser for keybind-launched GUI apps that consult $BROWSER
-- (shell rc-additions.sh sets the same for terminal-launched apps).
hl.env("BROWSER", "firefox")

-- Route omarchy-capture-screenshot into a Screenshots/ subdir under
-- Pictures, freeing the parent for other images. Same dual-set pattern
-- as BROWSER above — shell rc-additions.sh mirrors this for terminal-
-- launched invocations.
hl.env("OMARCHY_SCREENSHOT_DIR", os.getenv("HOME") .. "/Pictures/Screenshots")

-- TeX personal package tree lives in dotfiles (dotfiles/texmf/) instead
-- of the default ~/texmf/. Dual-set with rc-additions.sh so both keybind-
-- launched and terminal-launched LaTeX tooling see it.
hl.env("TEXMFHOME", os.getenv("HOME") .. "/code/dotfiles/texmf")

-- Per-machine overrides (not tracked in dotfiles; created by install.sh).
-- Loaded last so values here win.
pcall(require, "hypr.local")
