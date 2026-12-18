#!/bin/bash
# Headless Chromium (Thorium) + chromedriver + selenium, exactly as the guest test harness (kit/tools/wasm_test.py) expects.
source "$(dirname "$0")/lib.sh"; NW=$(cd "$(dirname "$0")/.." && pwd); source "$NW/VERSIONS.env"; SUDO=$(command -v sudo || true)
if [ -x /usr/bin/thorium-browser ] && [ -f /opt/chromium.org/thorium/chromedriver ]; then log "thorium already installed"; else
  run "$NW/scripts/retry.sh" 4 20 curl -fL --max-time 600 -o /tmp/thorium.deb "$THORIUM_DEB_URL"
  $SUDO dpkg -i /tmp/thorium.deb || $SUDO apt-get install -f -y --no-install-recommends
fi
$SUDO chmod +x /opt/chromium.org/thorium/chromedriver; pip show selenium >/dev/null 2>&1 || pip install --break-system-packages -q selenium
/usr/bin/thorium-browser --version | tail -1; /opt/chromium.org/thorium/chromedriver --version
