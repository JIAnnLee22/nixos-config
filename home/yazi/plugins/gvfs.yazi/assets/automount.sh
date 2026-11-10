#!/bin/sh

# Iterate over all automount units
for unit in $(systemctl list-units --type=automount --plain --no-pager --no-legend | awk '{print $1}'); do
  # Extract the mount path from the unit name
  path=$(systemctl show -p Where --value "$unit")

  # Skip certain system directories
  case "$path" in
  "" | /proc | /proc/* | /sys | /sys/* | /dev | /dev/*) continue ;;
  esac

  # Derive the corresponding .mount unit name from the path
  mount_unit=${unit%.automount}.mount

  # Check if the .mount unit is active (i.e., the filesystem is mounted)
  if systemctl is-active --quiet "$mount_unit"; then
    continue
  fi

  # If not mounted, log and then access the directory to trigger the automount
  timeout --kill-after=1s 5s stat -- "$path/." >/dev/null 2>&1 &
done
wait
