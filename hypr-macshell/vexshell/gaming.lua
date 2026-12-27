-- Vex Lab - Gaming Optimization Rules
-- Zero-latency direct tearing, direct scanout bypass, full opacity, and zero compositor overhead

local game_rules = {
  immediate = true,
  opacity = "1.0 1.0",
  tag = "-default-opacity",
  no_blur = true,
  no_shadow = true,
  no_dim = true,
  idle_inhibit = "fullscreen",
}

-- Steam Proton / Native Games
o.window("^steam_app_.*$", game_rules)
o.window("^steam_app_[0-9]+$", game_rules)

-- Wine / Proton / Lutris / Heroic Executables
o.window(".*\\.exe$", game_rules)
o.window("^wine64-preloader$", game_rules)
o.window("^wine-preloader$", game_rules)

-- Gamescope embedded compositor
o.window("^gamescope$", game_rules)
