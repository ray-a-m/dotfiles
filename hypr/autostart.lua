-- Extra autostart processes. Port of the pre-Quattro autostart.conf.
-- Omarchy's own autostart (shell, monitor-watch, udiskie) runs from the
-- defaults; these run in addition.

-- Anchor each session on the home workspace (middle of the 3×3 grid).
hl.on("hyprland.start", function()
  hl.dispatch(hl.dsp.focus({ workspace = "5" }))
end)

-- Bar: the omarchy-shell bar (decided 2026-08-14; GlassPill retired with
-- Quattro). Customizations live in the shell config, not here.

-- Spotify is NOT autostarted: music.sh launches it into special:music on
-- demand.
