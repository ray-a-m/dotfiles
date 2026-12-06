-- One set of workspaces for every monitor.
--
-- Omarchy gives each monitor a block of ten workspace ids of its own (laptop
-- panel 1-10, the next monitor 11-20; default/hypr/monitor-workspaces.lua).
-- When a monitor goes away, its workspaces join the block of the monitor that
-- stays, after that monitor's own. This machine shows one screen at a time
-- (docked = panel off, scripts/monitor-policy.sh), so each dock and undock
-- moved the windows to other numbers: laptop workspace 1 became 9 on the dock
-- monitor, and the numpad grid in the bar no longer matched the keys.
--
-- Here a slot is the workspace id on every monitor. Hyprland moves the
-- workspaces of a removed monitor to the monitor that stays and keeps their
-- ids, which is all this setup needs.
--
-- Load this after default.hypr.omarchy. The stock binds and event handlers
-- look these functions up at call time, so the replacements apply to them.

local workspaces = o and o.workspaces
if not workspaces then
  return
end

-- SUPER + n, SUPER + SHIFT + n and the bar cells all get their id here.
workspaces.workspace_id = function(_, slot)
  return slot
end

-- The stock reconcile moves workspaces between blocks on each monitor change
-- and config reload.
workspaces.reconcile = function() end
