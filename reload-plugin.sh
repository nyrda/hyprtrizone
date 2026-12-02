#!/usr/bin/env bash
# Hot-reloads the freshly built plugin into the running Hyprland session (./dev.sh reload).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_SO="${SCRIPT_DIR}/hyprtrizoneLayout.so"
LIVE_SO="${SCRIPT_DIR}/hyprtrizoneLayout-live-$$.so"

# "hyprctl keyword" only works with the legacy config parser; eval works under Lua configs.
set_layout() {
  hyprctl eval "hl.config({ general = { layout = \"$1\" } })"
}

# Get every workspace off the layout before its code is unloaded.
set_layout master

# Installed copies the session may have loaded: the path in the NixOS module's loader and the Omarchy path.
installed_copies() {
  local loader="/etc/xdg/hypr/hyprtrizone_plugin.lua"
  if [[ -f "${loader}" ]]; then
    grep -o '/[^"]*/hyprtrizoneLayout\.so' "${loader}" || true
  fi
  echo "${HOME}/.local/lib/hyprtrizone/hyprtrizoneLayout.so"
}

# Unload any previous live copies, the plain build, and installed copies. hyprctl cannot list plugin paths,
# so only known paths can be unloaded.
mapfile -t INSTALLED < <(installed_copies)
for f in "${SCRIPT_DIR}"/hyprtrizoneLayout-live-*.so "${PLUGIN_SO}" "${INSTALLED[@]}"; do
  [[ -f "$f" ]] && hyprctl plugin unload "$f" >/dev/null 2>&1 || true
done

# Load from a PID-unique filename so dlopen cannot hand back its cached handle of the old build.
rm -f "${SCRIPT_DIR}"/hyprtrizoneLayout-live-*.so
cp -f "${PLUGIN_SO}" "${LIVE_SO}"
hyprctl plugin load "${LIVE_SO}"
echo "Plugin path: ${LIVE_SO}"

set_layout hyprtrizone

# Another copy keeps the layout name, so the new build would not run.
COPIES="$(hyprctl plugin list | grep -c '^Plugin hyprtrizone ' || true)"
if (( COPIES > 1 )); then
  echo "error: ${COPIES} hyprtrizone plugins are loaded and the older one handles the layout." >&2
  echo "Unload the copy your configuration loads with: hyprctl plugin unload /path/to/hyprtrizoneLayout.so" >&2
  exit 1
fi
