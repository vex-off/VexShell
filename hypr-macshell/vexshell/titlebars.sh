#!/bin/sh
# Charge les barres de titre (paquet AUR hyprland-plugin-hyprbars). Sans lui, ou s'il ne va pas avec ce Hyprland, le bureau marche sans.
so=/usr/lib/libhyprbars.so
[ -f "$so" ] || exit 0
hyprctl plugin list | grep -q 'Plugin hyprbars by' && exit 0
hyprctl plugin load "$so" && hyprctl reload
