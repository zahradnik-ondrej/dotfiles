#!/bin/sh
# Lock the screen with hyprlock; mute the output while locked
# and restore the previous mute state after unlock.
SAVE="${XDG_RUNTIME_DIR:-/tmp}/mute-before-lock"

pidof hyprlock >/dev/null && exit 0

sink=$(pactl get-default-sink) || sink=
if [ -n "$sink" ] && [ ! -f "$SAVE" ]; then
    mute=$(pactl get-sink-mute "$sink" | sed -n 's/^[^:]*: //p')
    [ -n "$mute" ] && printf '%s\n%s\n' "$sink" "$mute" > "$SAVE"
fi
[ -n "$sink" ] && pactl set-sink-mute "$sink" 1

hyprlock

# A fingerprint unlock is not input activity, so hypridle does not notice it:
# turn the screen back on and undo the idle dimming here.
hyprctl dispatch 'hl.dsp.dpms({ action = "on" })' >/dev/null
"$HOME/.hyprland/brightness_dim.sh" --restore

if [ -f "$SAVE" ]; then
    { read -r sink; read -r mute; } < "$SAVE"
    rm -f "$SAVE"
    [ -n "$sink" ] && [ -n "$mute" ] && pactl set-sink-mute "$sink" "$mute"
fi
