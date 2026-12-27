-- Vex OS Look'n'Feel — Esthétique Mélancolique & Ronde
-- `decoration.rounding` pilote simultanément les fenêtres Hyprland et `Style.cornerRadius` dans Quickshell.
-- Les couleurs de bordures sont pilotées dynamiquement par le fond d'écran (theme/hyprland.lua).

hl.config({
  general = {
    gaps_in = 2,
    gaps_out = 4,
    border_size = 0,
    allow_tearing = true,
  },

  render = {
    -- 0 : sur la RTX, le scanout direct d'une fenêtre plein écran change le format
    -- (XR24 -> AR24), refait le mode de DP-1 et le laisse gris.
    direct_scanout = 0,
    -- 0 : sinon Chromium plein écran bascule DP-1 en HDR/wide gamut alors qu'il est en 8 bits
    -- (alerte « wide color gamut is enabled but the display is not in 10-bit mode »).
    cm_auto_hdr = 0,
  },

  decoration = {
    rounding = 18,
    rounding_power = 3,

    dim_inactive = true,
    dim_strength = 0.16,

    -- Ombre désactivée : sa teinte bleu nuit faisait une « aura » autour des fenêtres.
    shadow = {
      enabled = false,
      range = 28,
      render_power = 4,
      color = "rgba(050811bb)",
    },

    blur = {
      enabled = true,
      size = 8,
      passes = 3,
      new_optimizations = true,
      ignore_opacity = false,
      xray = false,
    },
  },

  group = {
    groupbar = {
      gradient_rounding = 12,
    },
  },


  cursor = {
    no_hardware_cursors = false,
  },

  misc = {
    vrr = 2, -- Adaptive-Sync / G-Sync Fullscreen (Odyssey G40B 240Hz)
  },
})

-- Courbe douce et mélancolique pour les transitions
hl.curve("melancholy", { type = "bezier", points = { { 0.16, 1.0 }, { 0.3, 1.0 } } })
hl.animation({ leaf = "windows", enabled = true, speed = 4.2, bezier = "melancholy" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 4.5, bezier = "melancholy", style = "popin 88%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 2.2, bezier = "melancholy", style = "popin 90%" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 4.2, bezier = "melancholy", style = "fade" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 4.5, bezier = "melancholy", style = "slide" })

-- Zero latency presentation for Steam games handled in hypr/gaming.lua

-- Vex IA - Barre flottante bas d'écran (Flou & rendu instantané)
