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
        central.connect(peripheral, options: nil)

        // CoreBluetooth can leave a connection attempt pending for an extended
        // period. Surface that state instead of making a tap appear to do nothing.
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self, weak peripheral] in
            guard let self,
                  let peripheral,
                  self.connectingPeripheralID == peripheral.identifier else { return }
            self.central.cancelPeripheralConnection(peripheral)
            self.connectingPeripheralID = nil
            self.selectedPeripheral = nil
            self.bluetoothState = "BLE connection timed out. The device may not accept a separate BLE connection while audio is connected."
            self.details.append("Connection attempt timed out after 15 seconds.")
        }
    }

    func disconnect() {
        guard let selectedPeripheral else { return }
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
    }

    func centralManager(_ central: CBCentralManager,
                        didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any],
                        rssi RSSI: NSNumber) {
        guard discoveredIDs.insert(peripheral.identifier).inserted else { return }
        devices.append(peripheral)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        connectingPeripheralID = nil
        selectedPeripheral = peripheral
        connectedName = peripheral.name ?? "Unnamed device"
        bluetoothState = "BLE diagnostic connection established"
        peripheral.delegate = self
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager,
                        didFailToConnect peripheral: CBPeripheral,
                        error: Error?) {
        connectingPeripheralID = nil
        selectedPeripheral = nil
        bluetoothState = "Connection failed: \(error?.localizedDescription ?? "Unknown error")"
        connectedName = nil
    }

    func centralManager(_ central: CBCentralManager,
                        didDisconnectPeripheral peripheral: CBPeripheral,
                        error: Error?) {
        connectingPeripheralID = nil
        selectedPeripheral = nil
        connectedName = nil
        batteryLevel = nil
        bluetoothState = error.map { "Disconnected: \($0.localizedDescription)" } ?? "Disconnected"
    }
}

extension BluetoothManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error {
            details.append("Service discovery error: \(error.localizedDescription)")
            return
        }
        guard let services = peripheral.services, !services.isEmpty else {
            details.append("No GATT services exposed.")
            return
        }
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
