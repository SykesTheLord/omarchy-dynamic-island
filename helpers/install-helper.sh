#!/bin/bash
# Install (or with --uninstall, remove) the passwordless lid-control helper.
# Run once as root: pkexec /path/to/install-helper.sh [--uninstall]
set -euo pipefail
export PATH=/usr/bin:/bin

HELPER_DEST=/usr/local/libexec/omarchy-lid-control-set
POLICY_DEST=/usr/share/polkit-1/actions/io.github.sykesthelord.lidcontrol.set-mode.policy
DROPIN=/etc/systemd/logind.conf.d/90-omarchy-lid-control.conf

fail() {
  echo "install-helper: $*" >&2
  exit 1
}

(( EUID == 0 )) || fail "must run as root (pkexec or sudo)"

case ${1:-} in
  --uninstall)
    rm -f "$HELPER_DEST" "$POLICY_DEST" "$DROPIN"
    rmdir /usr/local/libexec 2>/dev/null || true
    systemctl kill -s SIGHUP systemd-logind.service 2>/dev/null || true
    echo "Removed the lid-control helper, its polkit policy, and its logind override"
    exit 0
    ;;
  "") ;;
  *) fail "usage: install-helper.sh [--uninstall]" ;;
esac

src=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)
bash -n "$src/omarchy-lid-control-set" || fail "the helper has a syntax error; not installing it"

# The helper runs as root without a password, so it must live somewhere only
# root can modify - never the plugin folder in the user's home.
install -d -o root -g root -m 0755 /usr/local/libexec
install -o root -g root -m 0755 "$src/omarchy-lid-control-set" "$HELPER_DEST"
install -o root -g root -m 0644 "$src/io.github.sykesthelord.lidcontrol.set-mode.policy" "$POLICY_DEST"
echo "Installed $HELPER_DEST and $POLICY_DEST"
