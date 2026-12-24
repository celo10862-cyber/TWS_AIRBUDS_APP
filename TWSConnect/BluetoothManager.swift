
import Foundation
import Combine
import CoreBluetooth
import AVFAudio

// TWS CONNECT - Bluetooth Manager
// BLE diagnostics are independent of the iPhone Bluetooth audio route.

final class BluetoothManager: NSObject, ObservableObject {

    // MARK: - Published state

    @Published private(set) var bluetoothState = "Checking Bluetooth…"
    @Published private(set) var devices: [CBPeripheral] = []
    @Published private(set) var connectedName: String?
    @Published private(set) var batteryLevel: Int?
    @Published private(set) var details: [String] = []
    @Published private(set) var isScanning = false
    @Published private(set) var connectingPeripheralID: UUID?

    // Actual iPhone audio route
    @Published private(set) var audioOutputName: String?
    @Published private(set) var audioOutputType: String?
    @Published private(set) var isBluetoothAudioConnected = false

    // MARK: - Private properties

    private var central: CBCentralManager!
    private var selectedPeripheral: CBPeripheral?

    private var discoveredIDs = Set<UUID>()
    private var discoveryCallbackCount = 0

    private var advertisementSummaries: [UUID: String] = [:]
    private var advertisementConnectability: [UUID: Bool] = [:]
    private var connectabilityByID: [UUID: Bool] = [:]

    private var routeObserver: NSObjectProtocol?

    // MARK: - Initialization

    override init() {
        super.init()

        central = CBCentralManager(
            delegate: self,
            queue: .main
        )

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

    // MARK: - Audio route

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

    // MARK: - BLE scanning

    func scan() {
        guard central.state == .poweredOn else {
            bluetoothState = stateDescription(central.state)
            diagnostic("Scan rejected: Bluetooth is not powered on")
            return
        }

        devices.removeAll()
        discoveredIDs.removeAll()
        discoveryCallbackCount = 0

        advertisementSummaries.removeAll()
        advertisementConnectability.removeAll()
        connectabilityByID.removeAll()

        details.removeAll()

        diagnostic("CoreBluetooth authorization: \(authorizationDescription(CBManager.authorization))")
        diagnostic("Central scanning before start: \(central.isScanning)")

        let batteryService = CBUUID(string: "180F")
        let knownConnected = central.retrieveConnectedPeripherals(withServices: [batteryService])
        for peripheral in knownConnected {
            if discoveredIDs.insert(peripheral.identifier).inserted {
                devices.append(peripheral)
                diagnostic("Retrieved system-connected BLE peripheral: \(peripheral.name ?? "Unnamed device")")
                diagnostic("Peripheral ID: \(peripheral.identifier.uuidString)")
            }
        }

        isScanning = true
        bluetoothState = "Scanning for Bluetooth LE devices…"

        diagnostic("BLE scan started")
        diagnostic("Central state: \(stateDescription(central.state))")

        central.scanForPeripherals(
            withServices: nil,
            options: [
                CBCentralManagerScanOptionAllowDuplicatesKey: false
            ]
        )
        diagnostic("CoreBluetooth scan active: \(central.isScanning)")

        DispatchQueue.main.asyncAfter(
            deadline: .now() + 12
        ) { [weak self] in

            guard let self, self.isScanning else {
                return
            }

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

        diagnostic("BLE scan stopped")
        diagnostic("Total didDiscover callbacks: \(discoveryCallbackCount)")
    }

    // MARK: - BLE connection

    func connect(to peripheral: CBPeripheral) {

        if advertisementConnectability[peripheral.identifier] == false {
            connectingPeripheralID = nil
            selectedPeripheral = nil

            bluetoothState = "This BLE advertisement is non-connectable."

            diagnostic("Connection skipped: isConnectable=false")

            if let summary = advertisementSummaries[peripheral.identifier] {
                details.append(contentsOf: summary.components(separatedBy: "\n"))
            }

            return
        }

        stopScan()

        if connectabilityByID[peripheral.identifier] == false {
            connectingPeripheralID = nil
            selectedPeripheral = nil

            bluetoothState =
                "BLE advertisement is non-connectable. Bluetooth audio may still work."

            diagnostic("BLE connection skipped: device is non-connectable")

            return
        }

        selectedPeripheral = peripheral
        connectingPeripheralID = peripheral.identifier

        connectedName = nil
        batteryLevel = nil

        diagnostic(
            "Connect requested: \(peripheral.identifier.uuidString)"
        )

        diagnostic(
            "Device name: \(peripheral.name ?? "Unnamed device")"
        )

        diagnostic(
            "Peripheral state: \(peripheral.state.rawValue)"
        )

        guard central.state == .poweredOn else {
            connectingPeripheralID = nil
            bluetoothState = stateDescription(central.state)

            diagnostic("Connection not started: Bluetooth unavailable")
            return
        }

        if peripheral.state == .connected {
            connectingPeripheralID = nil

            connectedName = peripheral.name ?? "Unnamed device"

            bluetoothState = "BLE connected; discovering services…"

            peripheral.delegate = self
            peripheral.discoverServices(nil)

            diagnostic("Peripheral already connected; discovering services")

            return
        }

        if peripheral.state == .connecting {
            bluetoothState = "BLE connection already pending…"

            diagnostic("Peripheral is already connecting")

            return
        }

        bluetoothState = "Connecting to BLE diagnostic device…"

        diagnostic("Calling central.connect")

        central.connect(peripheral, options: nil)
    }

    func cancelConnection() {
        guard let peripheral = selectedPeripheral else {
            connectingPeripheralID = nil
            diagnostic("Cancel requested without selected peripheral")
            return
        }

        diagnostic("User cancelled BLE connection")

        central.cancelPeripheralConnection(peripheral)

        connectingPeripheralID = nil
        bluetoothState = "BLE connection cancellation requested"
    }

    func disconnect() {
        guard let peripheral = selectedPeripheral else {
            connectingPeripheralID = nil
            diagnostic("No selected BLE peripheral to disconnect")
            return
        }

        diagnostic(
            "BLE disconnect requested: \(peripheral.identifier.uuidString)"
        )

        central.cancelPeripheralConnection(peripheral)

        connectingPeripheralID = nil
        bluetoothState = "BLE disconnect requested"
    }

    // MARK: - Diagnostics

    private func diagnostic(_ message: String) {
        let line = "[TWS CONNECT] \(message)"

        details.append(line)

        if details.count > 120 {
            details.removeFirst(details.count - 120)
        }

        print(line)
    }

    private func authorizationDescription(_ authorization: CBManagerAuthorization) -> String {
        switch authorization {
        case .allowedAlways: return "Allowed"
        case .denied: return "Denied"
        case .restricted: return "Restricted"
        case .notDetermined: return "Not determined"
        @unknown default: return "Unknown authorization"
        }
    }

    private func stateDescription(_ state: CBManagerState) -> String {
        switch state {
        case .poweredOn:
            return "Bluetooth is on"

        case .poweredOff:
            return "Bluetooth is off"

        case .unauthorized:
            return "Bluetooth permission denied"

        case .unsupported:
            return "Bluetooth LE is not supported"

        case .resetting:
            return "Bluetooth is resetting"

        case .unknown:
            return "Bluetooth state unknown"

        @unknown default:
            return "Unknown Bluetooth state"
        }
    }

    private func propertyNames(
        _ properties: CBCharacteristicProperties
    ) -> String {

        var names: [String] = []

        if properties.contains(.read) {
            names.append("Read")
        }

        if properties.contains(.write) ||
            properties.contains(.writeWithoutResponse) {
            names.append("Write")
        }

        if properties.contains(.notify) ||
            properties.contains(.indicate) {
            names.append("Notify")
        }

        return names.isEmpty
            ? "No common read/write/notify property"
            : names.joined(separator: ", ")
    }
}

// MARK: - CBCentralManagerDelegate

extension BluetoothManager: CBCentralManagerDelegate {

    func centralManagerDidUpdateState(
        _ central: CBCentralManager
    ) {

        bluetoothState = stateDescription(central.state)

        diagnostic(
            "Central state changed: \(stateDescription(central.state))"
        )
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {

        discoveryCallbackCount += 1
        diagnostic("didDiscover callback #\(discoveryCallbackCount): \(peripheral.name ?? "Unnamed"), RSSI \(RSSI), keys: \(advertisementData.keys.sorted())")

        let localName = advertisementData[
            CBAdvertisementDataLocalNameKey
        ] as? String

        let deviceName = localName ??
            peripheral.name ??
            "Unnamed BLE device"

        let connectable = advertisementData[
            CBAdvertisementDataIsConnectable
        ] as? Bool

        // Store connectability consistently.
        advertisementConnectability[peripheral.identifier] = connectable
        connectabilityByID[peripheral.identifier] = connectable ?? true

        let serviceUUIDs = (
            advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]
        )?
        .map { $0.uuidString }
        .joined(separator: ", ") ?? "none"

        // Manufacturer data
        let manufacturerData: String

        if let data = advertisementData[
            CBAdvertisementDataManufacturerDataKey
        ] as? Data,
           !data.isEmpty {

            manufacturerData = data.map {
                String(format: "%02X", $0)
            }.joined(separator: " ")

        } else {
            manufacturerData = "none"
        }

        // Service data
        let serviceData: String

        if let values = advertisementData[
            CBAdvertisementDataServiceDataKey
        ] as? [CBUUID: Data],
           !values.isEmpty {

            serviceData = values.map { entry in

                let hex = entry.value.map {
                    String(format: "%02X", $0)
                }.joined(separator: " ")

                return "\(entry.key.uuidString)=\(hex)"

            }.sorted().joined(separator: "; ")

        } else {
            serviceData = "none"
        }

        let txPower = advertisementData[
            CBAdvertisementDataTxPowerLevelKey
        ] as? NSNumber

        let txPowerText = txPower?.stringValue ?? "not advertised"

        let connectableText = connectable.map {
            $0 ? "true" : "false"
        } ?? "not provided"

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

            details.append(
                contentsOf: summary.components(separatedBy: "\n")
            )

            diagnostic("Discovered BLE device: \(deviceName)")
        }
    }

    func centralManager(
        _ central: CBCentralManager,
        didConnect peripheral: CBPeripheral
    ) {

        connectingPeripheralID = nil

        selectedPeripheral = peripheral

        connectedName = peripheral.name ?? "Unnamed device"

        bluetoothState = "BLE diagnostic connection established"

        diagnostic(
            "BLE connection established: \(peripheral.identifier.uuidString)"
        )

        peripheral.delegate = self

        peripheral.discoverServices(nil)
    }

    func centralManager(
        _ central: CBCentralManager,
        didFailToConnect peripheral: CBPeripheral,
        error: Error?
    ) {

        connectingPeripheralID = nil
        selectedPeripheral = nil
        connectedName = nil

        let reason = error?.localizedDescription ??
            "No error details supplied"

        bluetoothState = "Connection failed: \(reason)"

        diagnostic("BLE connection failed: \(reason)")
    }

    func centralManager(
        _ central: CBCentralManager,
        didDisconnectPeripheral peripheral: CBPeripheral,
        error: Error?
    ) {

        connectingPeripheralID = nil
        selectedPeripheral = nil
        connectedName = nil
        batteryLevel = nil

        let reason = error?.localizedDescription

        bluetoothState = reason.map {
            "Disconnected: \($0)"
        } ?? "Disconnected"

        diagnostic(
            "BLE disconnected: \(reason ?? "no error")"
        )
    }
}

// MARK: - CBPeripheralDelegate

extension BluetoothManager: CBPeripheralDelegate {

    func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverServices error: Error?
    ) {

        if let error {
            details.append(
                "Service discovery error: \(error.localizedDescription)"
            )

            diagnostic("Service discovery failed: \(error.localizedDescription)")
            return
        }

        guard let services = peripheral.services,
              !services.isEmpty else {

            details.append("No GATT services exposed.")

            diagnostic("No GATT services found")

            return
        }

        diagnostic("GATT services discovered: \(services.count)")

        for service in services {

            details.append("Service: \(service.uuid.uuidString)")

            diagnostic("GATT service: \(service.uuid.uuidString)")

            peripheral.discoverCharacteristics(
                nil,
                for: service
            )
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service: CBService,
        error: Error?
    ) {

        if let error {
            details.append(
                "Characteristic error: \(error.localizedDescription)"
            )

            diagnostic("Characteristic discovery failed: \(error.localizedDescription)")

            return
        }

        guard let characteristics = service.characteristics else {
            diagnostic("No characteristics for \(service.uuid.uuidString)")
            return
        }

        diagnostic(
            "Characteristics discovered: \(characteristics.count)"
        )

        for characteristic in characteristics {

            let uuid = characteristic.uuid.uuidString
            let properties = propertyNames(characteristic.properties)

            details.append("  \(uuid): \(properties)")

            diagnostic("Characteristic \(uuid): \(properties)")

            if characteristic.properties.contains(.read) {
                peripheral.readValue(for: characteristic)
            }

            if characteristic.properties.contains(.notify) ||
                characteristic.properties.contains(.indicate) {

                peripheral.setNotifyValue(
                    true,
                    for: characteristic
                )
            }
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {

        if let error {
            details.append(
                "Read error: \(error.localizedDescription)"
            )

            diagnostic(
                "Characteristic read error: \(characteristic.uuid.uuidString)"
            )

            return
        }

        guard let data = characteristic.value,
              !data.isEmpty else {

            details.append(
                "  \(characteristic.uuid.uuidString): empty value"
            )

            diagnostic(
                "Empty characteristic: \(characteristic.uuid.uuidString)"
            )

            return
        }

        let hex = data.map {
            String(format: "%02X", $0)
        }.joined(separator: " ")

        details.append(
            "  VALUE \(characteristic.uuid.uuidString): [\(hex)]"
        )

        diagnostic(
            "Characteristic value: \(characteristic.uuid.uuidString) = \(hex)"
        )

        // Standard Bluetooth Battery Service:
        // Service UUID 180F
        // Battery Level Characteristic UUID 2A19

        if characteristic.uuid == CBUUID(string: "2A19") {

            let level = Int(data[0])

            if level <= 100 {

                batteryLevel = level

                details.append(
                    "Standard Battery Service: \(level)%"
                )

                diagnostic(
                    "Standard Battery Service reported \(level)%"
                )

            } else {

                details.append(
                    "Invalid battery percentage: \(level)"
                )

                diagnostic(
                    "Invalid battery value: \(level)"
                )
            }
        }
    }
}
