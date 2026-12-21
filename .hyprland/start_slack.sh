#!/bin/sh
# Start Slack hidden in the tray. Wait for the tray first (up to 30 s),
# otherwise it has nowhere to put its icon.
i=0
while [ "$i" -lt 30 ]; do
    busctl --user get-property org.kde.StatusNotifierWatcher /StatusNotifierWatcher \
        org.kde.StatusNotifierWatcher IsStatusNotifierHostRegistered 2>/dev/null | grep -q true && break
    i=$((i + 1)); sleep 1
done
exec slack -u
