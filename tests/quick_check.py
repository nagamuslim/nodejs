"""Minimal build_driver() for kit/tools/wasm_test.py (it imports this from $SKILL_DIR). Headless Thorium + its chromedriver."""
import os
def build_driver(headless=True):
    from selenium import webdriver
    from selenium.webdriver.chrome.options import Options
    from selenium.webdriver.chrome.service import Service
    o = Options(); o.binary_location = os.environ.get("THORIUM_BIN", "/usr/bin/thorium-browser")
    if headless: o.add_argument("--headless=new")
    for a in ("--no-sandbox", "--disable-dev-shm-usage", "--window-size=1200,1000"): o.add_argument(a)
    return webdriver.Chrome(service=Service(os.environ.get("THORIUM_DRIVER", "/opt/chromium.org/thorium/chromedriver")), options=o)
