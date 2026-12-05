#!/usr/bin/env bash
set -euo pipefail

BIN_DIR="${XDG_BIN_HOME:-$HOME/.local/bin}"
LIB_DIR="${XDG_DATA_HOME:-$HOME/.local/lib}/cursor-orphan-reaper"
UNIT_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"

systemctl --user disable --now cursor-orphan-reaper.timer 2>/dev/null || true
systemctl --user stop cursor-orphan-reaper.service 2>/dev/null || true
rm -f "$UNIT_DIR/cursor-orphan-reaper.service" "$UNIT_DIR/cursor-orphan-reaper.timer"
rm -f "$BIN_DIR/reap-cursor-orphans"
rm -rf "$LIB_DIR"
systemctl --user daemon-reload
echo "Uninstalled cursor-orphan-reaper."
