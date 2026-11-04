#!/bin/bash

MODE="${1:-dark}"

if [ "$MODE" = "light" ]; then
  GTK_THEME="Gruvbox-Green-Light"
  ICON_THEME="Gruvbox-Breeze-Light"
  PREFER_DARK="false"
else
  GTK_THEME="Gruvbox-Green-Dark"
  ICON_THEME="Gruvbox-Breeze"
  PREFER_DARK="true"
fi

for SCHEMA in org.cinnamon.desktop.interface org.gnome.desktop.interface; do
  gsettings set "$SCHEMA" gtk-theme   "$GTK_THEME"
  gsettings set "$SCHEMA" icon-theme  "$ICON_THEME"
done

for INI in "$HOME/.config/gtk-3.0/settings.ini" "$HOME/.config/gtk-4.0/settings.ini"; do
  if [ -f "$INI" ]; then
    sed -i "s/^gtk-theme-name=.*/gtk-theme-name=$GTK_THEME/; s/^gtk-icon-theme-name=.*/gtk-icon-theme-name=$ICON_THEME/; s/^gtk-application-prefer-dark-theme=.*/gtk-application-prefer-dark-theme=$PREFER_DARK/" "$INI"
  fi
done