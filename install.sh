#!/usr/bin/env bash
# Install cursor-orphan-reaper as a systemd --user timer.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="${XDG_BIN_HOME:-$HOME/.local/bin}"
LIB_DIR="${XDG_DATA_HOME:-$HOME/.local/lib}/cursor-orphan-reaper"
UNIT_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"

mkdir -p "$BIN_DIR" "$LIB_DIR" "$UNIT_DIR"

install -m 0755 "$REPO_DIR/reap-cursor-orphans.sh" "$LIB_DIR/reap-cursor-orphans.sh"
ln -sfn "$LIB_DIR/reap-cursor-orphans.sh" "$BIN_DIR/reap-cursor-orphans"

install -m 0644 "$REPO_DIR/systemd/cursor-orphan-reaper.service" \
  "$UNIT_DIR/cursor-orphan-reaper.service"
install -m 0644 "$REPO_DIR/systemd/cursor-orphan-reaper.timer" \
  "$UNIT_DIR/cursor-orphan-reaper.timer"

systemctl --user daemon-reload
systemctl --user enable --now cursor-orphan-reaper.timer
systemctl --user start cursor-orphan-reaper.service

echo "Installed."
echo "  script:  $BIN_DIR/reap-cursor-orphans"
echo "  timer:   systemctl --user status cursor-orphan-reaper.timer"
echo "  logs:    journalctl --user -u cursor-orphan-reaper.service -n 50"
echo "  dry-run: reap-cursor-orphans --dry-run --verbose"
