#!/usr/bin/env python3
"""TWS Connect BLE V5: skip BLE connection attempts for non-connectable advertisements."""
from __future__ import annotations
import argparse
import shutil
import sys
from datetime import datetime
from pathlib import Path

MARKER = "TWS_BLE_CONNECTABILITY_V5"

def replace_once(src: str, old: str, new: str, label: str) -> str:
    n = src.count(old)
    if n != 1:
        raise RuntimeError(f"{label}: expected exactly one anchor, found {n}; no files changed")
    return src.replace(old, new, 1)

def patch(src: str) -> str:
    if MARKER in src:
        return src
    src = replace_once(
        src,
        "    private var discoveredIDs = Set<UUID>()\n",
        "    private var discoveredIDs = Set<UUID>()\n"
        "    // " + MARKER + ": remember the advertisement's CoreBluetooth connectability flag.\n"
        "    private var connectabilityByID: [UUID: Bool] = [:]\n",
        "connectability storage",
    )
    src = replace_once(
        src,
        "        discoveredIDs.removeAll()\n",
        "        discoveredIDs.removeAll()\n"
        "        connectabilityByID.removeAll()\n",
        "scan reset",
    )
    src = replace_once(
        src,
        "        guard discoveredIDs.insert(peripheral.identifier).inserted else { return }\n"
        "        devices.append(peripheral)\n",
        "        // Apple's advertisement flag is the authoritative signal for whether this\n"
        "        // discovered peripheral accepts a separate BLE connection.\n"
        "        if let value = advertisementData[CBAdvertisementDataIsConnectable] as? NSNumber {\n"
        "            connectabilityByID[peripheral.identifier] = value.boolValue\n"
        "            details.append(\"ADV \\(peripheral.identifier.uuidString): connectable=\\(value.boolValue)\")\n"
        "        } else {\n"
        "            connectabilityByID[peripheral.identifier] = nil\n"
        "            details.append(\"ADV \\(peripheral.identifier.uuidString): connectability not reported by iOS\")\n"
        "        }\n"
        "        let advertised = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []\n"
        "        details.append(\"ADV services: \\(advertised.isEmpty ? \"none advertised\" : advertised.map { $0.uuidString }.joined(separator: \", \"))\")\n"
        "        guard discoveredIDs.insert(peripheral.identifier).inserted else { return }\n"
        "        devices.append(peripheral)\n",
        "advertisement capture",
    )
    old_connect = "    func connect(to peripheral: CBPeripheral) {\n        stopScan()\n"
    new_connect = (
        "    func connect(to peripheral: CBPeripheral) {\n"
        "        stopScan()\n"
        "        if connectabilityByID[peripheral.identifier] == false {\n"
        "            connectingPeripheralID = nil\n"
        "            selectedPeripheral = nil\n"
        "            connectedName = nil\n"
        "            bluetoothState = \"This BLE device advertises as non-connectable. Audio may still work over Bluetooth A2DP.\"\n"
        "            details.append(\"BLE connection skipped: iOS reported connectable=false for this advertisement.\")\n"
        "            details.append(\"This app cannot force a connection to a non-connectable BLE advertisement.\")\n"
        "            return\n"
        "        }\n"
    )
    src = replace_once(src, old_connect, new_connect, "connect guard")
    return src

def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("project", nargs="?", default=".", help="Project root containing TWSConnect/")
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()
    root = Path(args.project).expanduser().resolve()
    target = root / "TWSConnect" / "BluetoothManager.swift"
    if not target.is_file():
        print(f"ERROR: Not found: {target}", file=sys.stderr)
        return 2
    original = target.read_text(encoding="utf-8")
    try:
        updated = patch(original)
    except RuntimeError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 3
    if updated == original:
        print("Already patched with V5; no changes made.")
        return 0
    if args.dry_run:
        print("Dry run successful. Would update TWSConnect/BluetoothManager.swift only.")
        return 0
    backup = target.with_name(target.name + ".backup_v5_" + datetime.now().strftime("%Y%m%d_%H%M%S"))
    shutil.copy2(target, backup)
    target.write_text(updated, encoding="utf-8", newline="\n")
    print(f"Patched: {target}")
    print(f"Backup:  {backup}")
    print("V5 skips BLE connect() only when iOS explicitly reports connectable=false.")
    print("Unknown connectability remains allowed. A2DP audio-route code is untouched.")
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
