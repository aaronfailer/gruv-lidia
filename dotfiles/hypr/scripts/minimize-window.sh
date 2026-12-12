#!/bin/bash
addr=$(hyprctl activewindow -j | jq -r '.address')
hyprctl dispatch "hl.dsp.window.move({ workspace = 99, follow = false, window = \"address:$addr\" })"
