#!/usr/bin/env python3

import json
from pathlib import Path

feature = Path(__file__).resolve().parents[1]
root = feature.parent

script = feature / "bin/thunar-copy-location"
installer = feature / "scripts/install.sh"

assert script.exists(), "missing feature backend"
assert installer.exists(), "missing installer"
assert "wl-copy" in script.read_text()
assert "daemon" not in script.read_text()

data_path = (
    root
    / "01-YCC-CORE/03-CONTROL-BACKEND/data/other-features.json"
)

catalog_path = (
    root
    / "01-YCC-CORE/02-GUI-DESIGN/qml/yesko/pages/OtherFeatureCatalog.qml"
)

registry_path = (
    root
    / "01-YCC-CORE/02-GUI-DESIGN/qml/yesko/PageCompRegistry.qml"
)

data = json.loads(data_path.read_text())
cards = {
    entry["key"]: entry
    for entry in data["features"]
}

card = cards["thunar"]

assert card["folder"] == "12-THUNAR"
assert "Ctrl+Shift+C" in card["details"]

catalog = catalog_path.read_text()

assert 'key: "thunar"' in catalog
assert 'folder: "12-THUNAR"' in catalog

registry = registry_path.read_text()
assert 'featureKey: "thunar"' in registry
assert registry.index('featureKey: "wallpaper-control"') < registry.index('featureKey: "thunar"')
assert registry.index('featureKey: "thunar"') < registry.index('featureKey: "power"')

print("PASS: 12-THUNAR")
