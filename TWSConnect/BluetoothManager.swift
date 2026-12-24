import Foundation
import Combine
import CoreBluetooth
import AVFAudio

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
        details.removeAll()
        isScanning = true
        bluetoothState = "Scanning for Bluetooth LE devices…"
        details.append("[TWS_BLE_DIAGNOSTICS_V2] Scan started; central state=\(stateDescription(central.state))")
        central.scanForPeripherals(withServices: nil,
                                   options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in
            guard let self, self.isScanning else { return }
            self.stopScan()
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
        stopScan()
        selectedPeripheral = peripheral
        connectingPeripheralID = peripheral.identifier
        connectedName = nil
        batteryLevel = nil
        details.removeAll()
        bluetoothState = "Connecting to BLE diagnostic device…"
        details.append("[TWS_BLE_DIAGNOSTICS_V2] Connect requested: id=\(peripheral.identifier.uuidString), name=\(peripheral.name ?? "(no name)"), peripheralState=\(peripheral.state.rawValue), centralState=\(stateDescription(central.state))")
        central.connect(peripheral, options: nil)

        // Diagnostic timer only: do not cancel a pending CoreBluetooth request.
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self, weak peripheral] in
            guard let self,
                  let peripheral,
                  self.connectingPeripheralID == peripheral.identifier else { return }
            self.bluetoothState = "Still waiting for CoreBluetooth connection callback…"
            self.details.append("[TWS_BLE_DIAGNOSTICS_V2] No connect/fail callback after 15s; request remains pending and was NOT cancelled.")
        }
    }

    func cancelConnection() {
        guard let peripheral = selectedPeripheral else { return }
        details.append("[TWS_BLE_DIAGNOSTICS_V2] User cancelled connection request.")
        central.cancelPeripheralConnection(peripheral)
        connectingPeripheralID = nil
        bluetoothState = "BLE connection cancellation requested"
    }

    func disconnect() {
        guard let selectedPeripheral else { return }
        details.append("[TWS_BLE_DIAGNOSTICS_V2] User requested BLE disconnect.")
        central.cancelPeripheralConnection(selectedPeripheral)
        connectingPeripheralID = nil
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
        details.append("[TWS_BLE_DIAGNOSTICS_V2] Central state changed: \(stateDescription(central.state)) (raw=\(central.state.rawValue))")
    }

    func centralManager(_ central: CBCentralManager,
                        didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any],
                        rssi RSSI: NSNumber) {
        guard discoveredIDs.insert(peripheral.identifier).inserted else { return }
        devices.append(peripheral)

        let connectable = advertisementData[CBAdvertisementDataIsConnectable] as? NSNumber
        let localName = advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? peripheral.name ?? "(no name)"
        let serviceUUIDs = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID])?
            .map { $0.uuidString }.joined(separator: ", ") ?? "(none advertised)"
        let manufacturer = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data
        details.append("[TWS_BLE_DIAGNOSTICS_V2] ADV name=\(localName), id=\(peripheral.identifier.uuidString), RSSI=\(RSSI), connectable=\(connectable?.stringValue ?? "unknown"), peripheralState=\(peripheral.state.rawValue), services=\(serviceUUIDs), manufacturerBytes=\(manufacturer?.count ?? 0)")
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        connectingPeripheralID = nil
        selectedPeripheral = peripheral
        connectedName = peripheral.name ?? "Unnamed device"
        bluetoothState = "BLE diagnostic connection established"
        details.append("[TWS_BLE_DIAGNOSTICS_V2] didConnect: \(peripheral.identifier.uuidString), name=\(peripheral.name ?? "(no name)"), state=\(peripheral.state.rawValue)")
        peripheral.delegate = self
        peripheral.discoverServices(nil)
        details.append("[TWS_BLE_DIAGNOSTICS_V2] Requested GATT service discovery.")
    }

    func centralManager(_ central: CBCentralManager,
                        didFailToConnect peripheral: CBPeripheral,
                        error: Error?) {
        connectingPeripheralID = nil
        selectedPeripheral = nil
        bluetoothState = "Connection failed: \(error?.localizedDescription ?? "Unknown error")"
        connectedName = nil
        details.append("[TWS_BLE_DIAGNOSTICS_V2] didFailToConnect: \(error?.localizedDescription ?? "no error supplied"); id=\(peripheral.identifier.uuidString)")
    }

    func centralManager(_ central: CBCentralManager,
                        didDisconnectPeripheral peripheral: CBPeripheral,
                        error: Error?) {
        connectingPeripheralID = nil
        selectedPeripheral = nil
        connectedName = nil
        batteryLevel = nil
        bluetoothState = error.map { "Disconnected: \($0.localizedDescription)" } ?? "Disconnected"
        details.append("[TWS_BLE_DIAGNOSTICS_V2] didDisconnect: \(error?.localizedDescription ?? "no error supplied"); id=\(peripheral.identifier.uuidString)")
    }
}

extension BluetoothManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error {
            details.append("Service discovery error: \(error.localizedDescription)")
            return
        }
        guard let services = peripheral.services, !services.isEmpty else {
            details.append("[TWS_BLE_DIAGNOSTICS_V2] No GATT services exposed after successful connection.")
            return
        }
        details.append("[TWS_BLE_DIAGNOSTICS_V2] GATT service count: \(services.count)")
        for service in services {
            details.append("Service: \(service.uuid.uuidString)")
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didDiscoverCharacteristicsFor service: CBService,
                    error: Error?) {
        if let error {
            details.append("Characteristic error: \(error.localizedDescription)")
            return
        }
        guard let characteristics = service.characteristics else { return }
        for characteristic in characteristics {
            details.append("  \(characteristic.uuid.uuidString): \(propertyNames(characteristic.properties))")
            // Inspect every readable characteristic, not only standard battery 2A19.
            if characteristic.properties.contains(.read) {
                peripheral.readValue(for: characteristic)
            }
            if characteristic.properties.contains(.notify) ||
               characteristic.properties.contains(.indicate) {
                peripheral.setNotifyValue(true, for: characteristic)
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateValueFor characteristic: CBCharacteristic,
                    error: Error?) {
        if let error {
            details.append("Read error: \(error.localizedDescription)")
            return
        }
        guard let data = characteristic.value, !data.isEmpty else {
            details.append("  \(characteristic.uuid.uuidString): empty value")
            return
        }
        let hex = data.map { String(format: "%02X", $0) }.joined(separator: " ")
        details.append("  VALUE \(characteristic.uuid.uuidString): [\(hex)]")
        if characteristic.uuid == CBUUID(string: "2A19") {
            let level = Int(data[0])
            if level <= 100 {
                batteryLevel = level
                details.append("  Standard Battery Service: \(level)% (single reported value)")
            } else {
                details.append("  Invalid battery percentage: \(level)")
            }
        }
    }
}

// TWS_BLE_DIAGNOSTICS_V2
