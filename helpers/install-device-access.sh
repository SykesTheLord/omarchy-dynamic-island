#!/bin/bash
# Lets the person at the computer talk to one interface of a mouse or keyboard:
#   install-device-access.sh VENDOR:PRODUCT:INTERFACE ...   (hex)
# Run as root (pkexec). Only interfaces that carry nothing but the maker's own
# protocol are accepted, so no program can read what is typed through this.
set -euo pipefail
rules=/etc/udev/rules.d/70-dynamic-island-devices.rules
sys=${DYNAMIC_ISLAND_HIDRAW:-/sys/class/hidraw}
[[ ${DYNAMIC_ISLAND_RULES:-} && $EUID -ne 0 ]] && rules=$DYNAMIC_ISLAND_RULES
(($#)) || exit 2

vendor_only() {
  local h dir id
  for h in "$sys"/hidraw*; do
    dir=$(readlink -f "$h/device") || continue
    id=$(sed -n 's/^HID_ID=[0-9A-F]*:0*\([0-9A-F]\{4\}\):0*\([0-9A-F]\{4\}\)$/\1:\2/p' "$dir/uevent")
    [[ ${id,,} == "$1:$2" && $(<"$dir/../bInterfaceNumber") == "$3" ]] || continue
    # Every report descriptor opens with its usage page: 06 xx ff is the maker's.
    [[ $(od -An -tx1 -N3 "$dir/report_descriptor" | tr -d ' ') == 06??ff ]] && return 0
  done
  return 1
}

lines=()
for spec in "$@"; do
  [[ $spec =~ ^([0-9a-f]{4}):([0-9a-f]{4}):([0-9a-f]{2})$ ]] || { echo "bad device: $spec" >&2; exit 2; }
  v=${BASH_REMATCH[1]} p=${BASH_REMATCH[2]} i=${BASH_REMATCH[3]}
  vendor_only "$v" "$p" "$i" || { echo "not a settings interface: $spec" >&2; exit 3; }
  lines+=("SUBSYSTEM==\"hidraw\", ENV{ID_BUS}==\"usb\", ENV{ID_VENDOR_ID}==\"$v\", ENV{ID_MODEL_ID}==\"$p\", ENV{ID_USB_INTERFACE_NUM}==\"$i\", TAG+=\"uaccess\"")
done

new=$(mktemp)
trap 'rm -f "$new"' EXIT
{
  echo "# Dynamic Island: settings interfaces of mice and keyboards, for the active session."
  { [[ -f $rules ]] && grep '^SUBSYSTEM' "$rules"; printf '%s\n' "${lines[@]}"; } | sort -u
} >"$new"
install -Dm644 "$new" "$rules"
if ((EUID == 0)); then
  udevadm control --reload
  udevadm trigger --settle --subsystem-match=hidraw
fi
