import SwiftUI
import CoreBluetooth

struct ContentView: View {
    @StateObject private var bluetooth = BluetoothManager()

    private let background = Color(red: 0.035, green: 0.04, blue: 0.055)
    private let panel = Color(red: 0.085, green: 0.095, blue: 0.12)
    private let accent = Color(red: 0.35, green: 0.62, blue: 1.0)

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 18) {
                    header
                    earbudsCard
                    batteryCards
                    connectionCard
                    scannerCard
                    diagnosticsCard
                    footer
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 30)
            }
            .background(background.ignoresSafeArea())
            .navigationBarHidden(true)
        }
        .navigationViewStyle(.stack)
        .preferredColorScheme(.dark)
        .onAppear { bluetooth.refreshAudioRoute() }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 5) {
                Text("TWS CONNECT")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .tracking(2.4)
                    .foregroundColor(accent)
                Text("Your earbuds,")
                    .font(.system(size: 29, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                Text("your sound.")
                    .font(.system(size: 29, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.65))
            }
            Spacer()
            Image(systemName: "waveform")
                .font(.system(size: 23, weight: .semibold))
                .foregroundColor(accent)
                .frame(width: 52, height: 52)
                .background(panel)
                .clipShape(Circle())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 10)
    }

    private var earbudsCard: some View {
        VStack(spacing: 12) {
            HStack {
                Text("YOUR EARBUDS")
                    .font(.system(size: 11, weight: .bold))
                    .tracking(1.5)
                    .foregroundColor(.white.opacity(0.55))
                Spacer()
                Circle().fill(bluetooth.isBluetoothAudioConnected ? Color.green : Color.gray)
                    .frame(width: 7, height: 7)
                Text(bluetooth.isBluetoothAudioConnected ? "Audio connected" : "Audio not connected")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.white.opacity(0.75))
            }
            HStack(spacing: 22) {
                earbud(symbol: "earbuds")
                earbud(symbol: "earbuds")
            }
            .padding(.vertical, 10)
            Text(bluetooth.audioOutputName ?? "White TWS earbuds")
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .foregroundColor(.white)
            Text(bluetooth.isBluetoothAudioConnected
                 ? "iPhone audio is routed to this Bluetooth device"
                 : "Connect TWS in iPhone Settings → Bluetooth")
                .font(.system(size: 12))
                .foregroundColor(.white.opacity(0.48))
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(colors: [Color(red: 0.13, green: 0.15, blue: 0.19), panel],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.white.opacity(0.07), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 24))
    }

    private var batteryCards: some View {
        VStack(alignment: .leading, spacing: 13) {
            sectionTitle("BATTERY STATUS", icon: "battery.100")
            HStack(spacing: 10) {
                batteryTile(title: "LEFT", symbol: "earbuds")
                batteryTile(title: "RIGHT", symbol: "earbuds")
                batteryTile(title: "CASE", symbol: "battery.100")
            }
            if let level = bluetooth.batteryLevel {
                HStack {
                    Text("Accessory-reported battery")
                        .foregroundColor(.white.opacity(0.7))
                    Spacer()
                    Text("\(level)%")
                        .fontWeight(.bold)
                        .foregroundColor(.green)
                }
                .font(.system(size: 12))
            }
            Text("Separate left, right and case percentages require separate readings from the earbuds. A single BLE value is shown separately and is not guessed to represent all three.")
                .font(.system(size: 10))
                .foregroundColor(.white.opacity(0.45))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(panel)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private func batteryTile(title: String, symbol: String) -> some View {
        VStack(spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 25, weight: .light))
                .foregroundColor(.white.opacity(0.85))
                .frame(height: 32)
            Text("--%")
                .font(.system(size: 19, weight: .semibold, design: .rounded))
                .foregroundColor(.white.opacity(0.55))
            Text(title)
                .font(.system(size: 9, weight: .bold))
                .tracking(1)
                .foregroundColor(.white.opacity(0.5))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 13)
        .background(Color.white.opacity(0.045))
        .clipShape(RoundedRectangle(cornerRadius: 15))
        .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color.white.opacity(0.06), lineWidth: 1))
    }

    private func earbud(symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 55, weight: .ultraLight))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(
                LinearGradient(colors: [.white, Color(white: 0.68)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            .frame(width: 105, height: 90)
            .background(Color.white.opacity(0.045))
            .clipShape(RoundedRectangle(cornerRadius: 22))
    }

    private var connectionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("BLUETOOTH AUDIO", icon: "bluetooth")
            HStack(spacing: 9) {
                Image(systemName: bluetooth.isBluetoothAudioConnected ? "checkmark.circle.fill" : "info.circle")
                    .foregroundColor(bluetooth.isBluetoothAudioConnected ? .green : accent)
                VStack(alignment: .leading, spacing: 3) {
                    Text(bluetooth.isBluetoothAudioConnected ? "Connected to audio output" : "No Bluetooth audio route active")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white.opacity(0.9))
                    Text(bluetooth.audioOutputName ?? "Current output: iPhone or another non-Bluetooth route")
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.55))
                }
            }
            if let outputType = bluetooth.audioOutputType {
                Text("Output profile: \(outputType)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(.white.opacity(0.42))
            }
            Divider().overlay(Color.white.opacity(0.08))
            sectionTitle("BLE HARDWARE DIAGNOSTICS", icon: "waveform.path.ecg")
            Text(bluetooth.bluetoothState)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.white.opacity(0.7))
            if let battery = bluetooth.batteryLevel {
                HStack {
                    Label("BLE battery characteristic", systemImage: "battery.100")
                    Spacer()
                    Text("\(battery)%").bold()
                }
                .font(.system(size: 13))
                .foregroundColor(.green)
            } else {
                Text("Battery level is shown only if the earbuds expose a readable BLE Battery Service.")
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.45))
            }
            if bluetooth.connectedName != nil {
                Button(action: bluetooth.disconnect) {
                    Label("Disconnect BLE diagnostic session", systemImage: "xmark.circle")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.red.opacity(0.9))
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(panel)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private var scannerCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                sectionTitle("NEARBY BLE DEVICES", icon: "dot.radiowaves.left.and.right")
                Spacer()
                if bluetooth.connectingPeripheralID != nil {
                    Button("Cancel") {
                        bluetooth.cancelConnection()
                    }
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.orange)
                }
                Button(bluetooth.isScanning ? "Stop" : "Scan") {
                    bluetooth.isScanning ? bluetooth.stopScan() : bluetooth.scan()
                }
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(accent)
            }
            Text("Optional BLE hardware scan. Your normal TWS audio connection may not appear here; pair audio in iPhone Settings → Bluetooth.")
                .font(.system(size: 12))
                .foregroundColor(.white.opacity(0.48))
                .fixedSize(horizontal: false, vertical: true)

            if bluetooth.isScanning {
                HStack(spacing: 8) {
                    ProgressView().tint(accent)
                    Text("Scanning for 12 seconds…")
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.65))
                }
            }

            if bluetooth.devices.isEmpty {
                Text("No devices listed yet. Tap Scan to search.")
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.55))
                    .padding(.vertical, 8)
            } else {
                ForEach(bluetooth.devices, id: \.identifier) { device in
                    Button {
                        bluetooth.connect(to: device)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "headphones")
                                .foregroundColor(accent)
                                .frame(width: 36, height: 36)
                                .background(accent.opacity(0.12))
                                .clipShape(Circle())
                            VStack(alignment: .leading, spacing: 3) {
                                Text(device.name ?? "Unnamed BLE device")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.white)
                                Text(device.identifier.uuidString)
                                    .font(.system(size: 9, design: .monospaced))
                                    .foregroundColor(.white.opacity(0.4))
                                    .lineLimit(1)
                            }
                            Spacer()
                            if bluetooth.connectingPeripheralID == device.identifier {
                                ProgressView()
                                    .tint(accent)
                                Text("Connecting")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundColor(accent)
                            } else if bluetooth.connectedName != nil && bluetooth.connectedName == (device.name ?? "Unnamed device") {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(.green)
                            } else {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(.white.opacity(0.35))
                            }
                        }
                        .padding(10)
                        .background(Color.white.opacity(0.035))
                        .clipShape(RoundedRectangle(cornerRadius: 13))
                    }
                    .buttonStyle(.plain)
                    .disabled(bluetooth.connectingPeripheralID != nil)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(panel)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private var diagnosticsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("HARDWARE DIAGNOSTICS", icon: "waveform.path.ecg")
            // TWS_BLE_DIAGNOSTICS_V3_CANCEL_UI: cancel only the optional BLE request.
            if bluetooth.connectingPeripheralID != nil {
                Button(action: bluetooth.disconnect) {
                    Label("Cancel pending BLE connection", systemImage: "xmark.circle")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.orange)
                }
            }
            if bluetooth.details.isEmpty {
                Text("Optional BLE inspection. Connect to a discovered BLE device only to inspect services and characteristics it exposes.")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.48))
            } else {
                ForEach(Array(bluetooth.details.enumerated()), id: \.offset) { entry in
                    Text(entry.element)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.white.opacity(0.75))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(panel)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private var footer: some View {
        Text("TWS Connect monitors the active iPhone audio route. BLE scanning is a separate diagnostic feature and does not pair or control standard Bluetooth audio. Battery and private earbud controls are available only when the hardware exposes them.")
            .font(.system(size: 10))
            .foregroundColor(.white.opacity(0.38))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 8)
    }

    private func sectionTitle(_ title: String, icon: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
            Text(title)
                .tracking(1.2)
        }
        .font(.system(size: 11, weight: .bold))
        .foregroundColor(.white.opacity(0.65))
    }
}

// TWS_BLE_DIAGNOSTICS_V2
