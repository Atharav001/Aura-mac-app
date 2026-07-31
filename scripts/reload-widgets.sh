#!/bin/bash
# Ask macOS to rescan WidgetKit extensions for Aura.
set -euo pipefail

# Restart widget-related daemons (safe; used during widget development)
killall -9 WidgetKit_Agent 2>/dev/null || true
killall -9 chronod 2>/dev/null || true
killall -9 NotificationCenter 2>/dev/null || true

# Touch the app so LaunchServices reindexes
if [[ -d /Applications/Aura.app ]]; then
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/Aura.app
fi

echo "Widget daemons restarted. Open Edit Widgets and search for Aura."
