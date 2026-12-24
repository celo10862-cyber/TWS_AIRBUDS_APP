import Foundation
import Combine
import CoreBluetooth
import AVFoundation

// TWS_BLE_DIAGNOSTICS_V3: BLE-only diagnostics; AVAudioSession/A2DP route is untouched.
// TWS_BLE_DIAGNOSTICS_V4: preserve advertisement diagnostics through connection attempt.
final class BluetoothManager: NSObject, ObservableObject {
    @Published private(set) var bluetoothState = "Checking Bluetooth…"
    @Published private(set) var devices: [CBPeripheral] = []
    @Published private(set) var connectedName: String?
    @Published private(set) var batteryLevel: Int?
    @Published private(set) var details: [String] = []
    @Published private(set) var isScanning = false
    @Published private(set) var connectingPeripheralID: UUID?

    // Actual iPhone audio route; separate from optional BLE diagnostics.
    @Published private(set) var audioOutputName: String?
    @Published private(set) var audioOutputType: String?
    @Published private(set) var isBluetoothAudioConnected = false


    private var central: CBCentralManager!
    private var selectedPeripheral: CBPeripheral?
    private var discoveredIDs = Set<UUID>()
    // BLE Advertisement Diagnostics (added by patcher)
    private var advertisementSummaries: [UUID: String] = [:]
    private var advertisementConnectability: [UUID: Bool] = [:]
    // TWS_BLE_CONNECTABILITY_V5: remember the advertisement's CoreBluetooth connectability flag.
    private var connectabilityByID: [UUID: Bool] = [:]
    private var routeObserver: NSObjectProtocol?


    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)

        routeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] _ in
            self?.refreshAudioRoute()
        }
        refreshAudioRoute()

    }

    deinit {
        if let routeObserver {
            NotificationCenter.default.removeObserver(routeObserver)
        }
    }

    func refreshAudioRoute() {
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        let bluetoothOutput = outputs.first {
            $0.portType == .bluetoothA2DP ||
            $0.portType == .bluetoothHFP ||
            $0.portType == .bluetoothLE
        }

        isBluetoothAudioConnected = bluetoothOutput != nil
        audioOutputName = bluetoothOutput?.portName
        audioOutputType = bluetoothOutput?.portType.rawValue
    }

    func scan() {
        guard central.state == .poweredOn else {
            bluetoothState = stateDescription(central.state)
            return
        }
        devices.removeAll()
        discoveredIDs.removeAll()
        advertisementSummaries.removeAll()
        advertisementConnectability.removeAll()
        connectabilityByID.removeAll()
        details.removeAll()
        isScanning = true
        bluetoothState = "Scanning for Bluetooth LE devices…"
        details.append("[TWS_BLE_DIAGNOSTICS_V2] Scan started; central state=\(stateDescription(central.state))")
        probeSystemBattery()
        central.scanForPeripherals(withServices: nil,
                                   options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in
            guard let self, self.isScanning else { return }
            self.stopScan()
        }
    }

    // EXPERIMENT: private iOS classes. Sideload testing only, not App Store safe.
    private func probeSystemBattery() {
        func read(_ object: NSObject, _ name: String) -> Any? {
            guard object.responds(to: NSSelectorFromString(name)) else { return nil }
            return object.value(forKey: name)
        }
        let shared = NSSelectorFromString("sharedSystemAudioContext")
        guard let type = NSClassFromString("AVOutputContext") as? NSObject.Type,
              type.responds(to: shared),
              let context = type.perform(shared)?.takeUnretainedValue() as? NSObject else {
            details.append("BATTERY PROBE: system audio context unavailable")
            return
        }
        let outputs = read(context, "outputDevices") as? [NSObject] ?? []
        if outputs.isEmpty {
            details.append("BATTERY PROBE: no output devices returned")
        }
        for device in outputs {
            let name = read(device, "name") as? String ?? "unknown"
            let level = read(device, "batteryLevel").map { "\($0)" } ?? "not available"
            details.append("BATTERY PROBE: \(name), raw batteryLevel=\(level)")
        }
    }

    func stopScan() {
        central.stopScan()
        isScanning = false
        if connectedName == nil {
            bluetoothState = devices.isEmpty
                ? "No Bluetooth LE devices found"
                : "Found \(devices.count) Bluetooth LE device(s)"
        }
    }

    func connect(to peripheral: CBPeripheral) {
        if advertisementConnectability[peripheral.identifier] == false {
            connectingPeripheralID = nil
            selectedPeripheral = nil
            connectedName = nil
            batteryLevel = nil
            bluetoothState = "This BLE advertisement is non-connectable."
            details.append("Connection skipped: iOS reported isConnectable=false.")
            if let summary = advertisementSummaries[peripheral.identifier] {
                details.append(contentsOf: summary.components(separatedBy: "\n"))
            }
            return
        }
        stopScan()
        if connectabilityByID[peripheral.identifier] == false {
            connectingPeripheralID = nil
            selectedPeripheral = nil
            connectedName = nil
            bluetoothState = "This BLE device advertises as non-connectable. Audio may still work over Bluetooth A2DP."
            details.append("BLE connection skipped: iOS reported connectable=false for this advertisement.")
            details.append("This app cannot force a connection to a non-connectable BLE advertisement.")
            return
        }
        selectedPeripheral = peripheral
        connectingPeripheralID = peripheral.identifier
        connectedName = nil
        batteryLevel = nil

        // Keep the scan's ADV diagnostics visible after the user selects a device.
        // V3 cleared this array here, erasing connectable/RSSI/service information.
        diagnostic("V4 preserving prior scan advertisement records for selected device")
        diagnostic("Connect requested: id=\(peripheral.identifier.uuidString), name=\(peripheral.name ?? "(no name)"), peripheralState=\(peripheral.state.rawValue), centralState=\(stateDescription(central.state))")

        guard central.state == .poweredOn else {
            connectingPeripheralID = nil
            bluetoothState = stateDescription(central.state)
            diagnostic("Connect not started: central manager is not powered on")
            return
        }

        if peripheral.state == .connected {
            connectingPeripheralID = nil
            connectedName = peripheral.name ?? "Unnamed device"
            bluetoothState = "BLE peripheral already connected; discovering services…"
            peripheral.delegate = self
            diagnostic("Peripheral already connected; starting GATT service discovery")
            peripheral.discoverServices(nil)
            return
        }
        if peripheral.state == .connecting {
            diagnostic("Peripheral is already connecting; waiting for CoreBluetooth callback")
            bluetoothState = "BLE connection already pending…"
            return
        }

        bluetoothState = "Connecting to BLE diagnostic device…"
        diagnostic("Calling central.connect; no timeout cancellation will be applied")
        central.connect(peripheral, options: nil)
    }

    func cancelConnection() {
        guard let peripheral = selectedPeripheral else { return }
        details.append("[TWS_BLE_DIAGNOSTICS_V2] User cancelled connection request.")
        central.cancelPeripheralConnection(peripheral)
        connectingPeripheralID = nil
        bluetoothState = "BLE connection cancellation requested"
    }

    func disconnect() {
        guard let selectedPeripheral else {
            diagnostic("Cancel requested but no selected peripheral is retained")
            connectingPeripheralID = nil
            return
        }
        diagnostic("User requested BLE disconnect/cancel: id=\(selectedPeripheral.identifier.uuidString), state=\(selectedPeripheral.state.rawValue)")
        central.cancelPeripheralConnection(selectedPeripheral)
        connectingPeripheralID = nil
        bluetoothState = "BLE disconnect/cancel requested; waiting for CoreBluetooth callback"
    }

    private func diagnostic(_ message: String) {
        let line = "[TWS_BLE_DIAGNOSTICS_V3] \(message)"
        details.append(line)
        if details.count > 120 { details.removeFirst(details.count - 120) }
        print(line)
    }

    private func stateDescription(_ state: CBManagerState) -> String {
        switch state {
        case .poweredOn: return "Bluetooth is on"
        case .poweredOff: return "Bluetooth is off"
        case .unauthorized: return "Bluetooth permission denied"
        case .unsupported: return "Bluetooth LE is not supported"
        case .resetting: return "Bluetooth is resetting"
        case .unknown: return "Bluetooth state unknown"
        @unknown default: return "Unknown Bluetooth state"
        }
    }

    private func propertyNames(_ properties: CBCharacteristicProperties) -> String {
        var names: [String] = []
        if properties.contains(.read) { names.append("Read") }
        if properties.contains(.write) || properties.contains(.writeWithoutResponse) { names.append("Write") }
        if properties.contains(.notify) || properties.contains(.indicate) { names.append("Notify") }
        return names.isEmpty ? "No common read/write/notify property" : names.joined(separator: ", ")
    }
}

extension BluetoothManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        bluetoothState = stateDescription(central.state)
        diagnostic("Central state changed: \(stateDescription(central.state)) (raw=\(central.state.rawValue))")
    }

    func centralManager(_ central: CBCentralManager,
                        didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any],
                        rssi RSSI: NSNumber) {
        // Skip Windows PC beacons (Microsoft ID 0x0006, scenario 0x01). These are not earbuds.
        if let data = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data,
           Array(data.prefix(3)) == [0x06, 0x00, 0x01] {
            return
        }

        let localName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let deviceName = localName ?? peripheral.name ?? "Unnamed BLE device"
        let connectable = advertisementData[CBAdvertisementDataIsConnectable] as? Bool
        advertisementConnectability[peripheral.identifier] = connectable

        let serviceUUIDs = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID])?
            .map { $0.uuidString }.joined(separator: ", ") ?? "none"

        let manufacturerData: String
        if let data = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data,
           !data.isEmpty {
            manufacturerData = data.map { String(format: "%02X", $0) }.joined(separator: " ")
        } else {
            manufacturerData = "none"
        }

        let serviceData: String
        if let values = advertisementData[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data],
           !values.isEmpty {
            serviceData = values.map { entry in
                let hex = entry.value.map { String(format: "%02X", $0) }.joined(separator: " ")
                return "\(entry.key.uuidString)=\(hex)"
            }.sorted().joined(separator: "; ")
        } else {
            serviceData = "none"
        }

        let txPower = advertisementData[CBAdvertisementDataTxPowerLevelKey] as? NSNumber
        let txPowerText = txPower?.stringValue ?? "not advertised"
        let connectableText = connectable.map { $0 ? "true" : "false" } ?? "not provided"

        let summary = [
            "BLE Advertisement Diagnostics",
            "Device: \(deviceName)",
            "Peripheral name: \(peripheral.name ?? "nil")",
            "Identifier: \(peripheral.identifier.uuidString)",
            "RSSI: \(RSSI) dBm",
            "Connectable: \(connectableText)",
            "Advertised services: \(serviceUUIDs)",
            "Manufacturer data: \(manufacturerData)",
            "Service data: \(serviceData)",
            "TX power: \(txPowerText)"
        ].joined(separator: "\n")
        advertisementSummaries[peripheral.identifier] = summary

        if discoveredIDs.insert(peripheral.identifier).inserted {
            devices.append(peripheral)
            details.append(contentsOf: summary.components(separatedBy: "\n"))
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        connectingPeripheralID = nil
        selectedPeripheral = peripheral
        connectedName = peripheral.name ?? "Unnamed device"
        bluetoothState = "BLE diagnostic connection established"
        diagnostic("didConnect received: id=\(peripheral.identifier.uuidString), name=\(connectedName ?? "(no name)")")
        peripheral.delegate = self
        diagnostic("Starting discoverServices(nil)")
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager,
                        didFailToConnect peripheral: CBPeripheral,
                        error: Error?) {
        connectingPeripheralID = nil
        selectedPeripheral = nil
        connectedName = nil
        let reason = error?.localizedDescription ?? "No error details supplied"
        bluetoothState = "Connection failed: \(reason)"
        diagnostic("didFailToConnect received: id=\(peripheral.identifier.uuidString), error=\(reason)")
    }

    func centralManager(_ central: CBCentralManager,
                        didDisconnectPeripheral peripheral: CBPeripheral,
                        error: Error?) {
        connectingPeripheralID = nil
        selectedPeripheral = nil
        connectedName = nil
        batteryLevel = nil
        let reason = error?.localizedDescription
        bluetoothState = reason.map { "Disconnected: \( $0 )" } ?? "Disconnected"
        diagnostic("didDisconnectPeripheral received: id=\(peripheral.identifier.uuidString), error=\(reason ?? "none")")
    }
}

extension BluetoothManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error {
            details.append("Service discovery error: \(error.localizedDescription)")
            diagnostic("didDiscoverServices error: \(error.localizedDescription)")
            return
        }
        guard let services = peripheral.services, !services.isEmpty else {
            details.append("No GATT services exposed.")
            diagnostic("didDiscoverServices returned zero services")
            return
        }
        diagnostic("didDiscoverServices success: count=\(services.count)")
        for service in services {
            details.append("Service: \(service.uuid.uuidString)")
            diagnostic("GATT service: \(service.uuid.uuidString)")
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didDiscoverCharacteristicsFor service: CBService,
                    error: Error?) {
        if let error {
            details.append("Characteristic error: \(error.localizedDescription)")
            diagnostic("didDiscoverCharacteristics error for \(service.uuid.uuidString): \(error.localizedDescription)")
            return
        }
        guard let characteristics = service.characteristics else {
            diagnostic("No characteristics array for service \(service.uuid.uuidString)")
            return
        }
        diagnostic("Characteristics discovered for service \(service.uuid.uuidString): count=\(characteristics.count)")
        for characteristic in characteristics {
            details.append("  \(characteristic.uuid.uuidString): \(propertyNames(characteristic.properties))")
            diagnostic("Characteristic \(characteristic.uuid.uuidString): \(propertyNames(characteristic.properties))")
            if characteristic.properties.contains(.read) {
                peripheral.readValue(for: characteristic)
            }
            if characteristic.properties.contains(.notify) || characteristic.properties.contains(.indicate) {
                peripheral.setNotifyValue(true, for: characteristic)
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateValueFor characteristic: CBCharacteristic,
                    error: Error?) {
        if let error {
            details.append("Read error: \(error.localizedDescription)")
            diagnostic("didUpdateValue error for \(characteristic.uuid.uuidString): \(error.localizedDescription)")
            return
        }
        guard let data = characteristic.value, !data.isEmpty else {
            details.append("  \(characteristic.uuid.uuidString): empty value")
            diagnostic("Characteristic value empty: \(characteristic.uuid.uuidString)")
            return
        }
        let hex = data.map { String(format: "%02X", $0) }.joined(separator: " ")
        details.append("  VALUE \(characteristic.uuid.uuidString): [\(hex)]")
        diagnostic("Characteristic value: uuid=\(characteristic.uuid.uuidString), bytes=\(hex)")
        if characteristic.uuid == CBUUID(string: "2A19") {
            let level = Int(data[0])
            if level <= 100 {
                batteryLevel = level
                details.append("  Standard Battery Service: \(level)% (single reported value)")
                diagnostic("Standard Battery Service reported \(level)%")
            } else {
                details.append("  Invalid battery percentage: \(level)")
                diagnostic("Invalid 2A19 battery value: \(level)")
            }
        }
    }
}

// TWS_BLE_DIAGNOSTICS_V2
