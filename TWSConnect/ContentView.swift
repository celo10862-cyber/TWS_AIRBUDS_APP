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
                Circle().fill(bluetooth.connectedName == nil ? Color.gray : Color.green)
                    .frame(width: 7, height: 7)
                Text(bluetooth.connectedName == nil ? "Not connected" : "Connected")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.white.opacity(0.75))
            }
            HStack(spacing: 22) {
                earbud(symbol: "earbuds")
                earbud(symbol: "earbuds")
            }
            .padding(.vertical, 10)
            Text(bluetooth.connectedName ?? "White TWS earbuds")
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .foregroundColor(.white)
            Text("AirPods-style companion interface")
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
            sectionTitle("CONNECTION", icon: "bluetooth")
            Text(bluetooth.bluetoothState)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.white.opacity(0.85))
            if let battery = bluetooth.batteryLevel {
                HStack {
                    Label("BLE battery characteristic", systemImage: "battery.100")
                    Spacer()
                    Text("\(battery)%").bold()
                }
                .font(.system(size: 13))
                .foregroundColor(.green)
            } else {
                Text("Battery level has not been exposed by a readable BLE Battery Service.")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.48))
            }
            if bluetooth.connectedName != nil {
                Button(action: bluetooth.disconnect) {
                    Label("Disconnect BLE device", systemImage: "xmark.circle")
                        .font(.system(size: 13, weight: .semibold))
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
                Button(bluetooth.isScanning ? "Stop" : "Scan") {
                    bluetooth.isScanning ? bluetooth.stopScan() : bluetooth.scan()
                }
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(accent)
            }
            Text("Scan for Bluetooth Low Energy devices. Standard Bluetooth audio devices may not appear here.")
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
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(.white.opacity(0.35))
                        }
                        .padding(10)
                        .background(Color.white.opacity(0.035))
                        .clipShape(RoundedRectangle(cornerRadius: 13))
                    }
                    .buttonStyle(.plain)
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
            if bluetooth.details.isEmpty {
                Text("Connect to a discovered BLE device to inspect its GATT services and characteristics.")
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
        Text("TWS Connect reads only Bluetooth LE information exposed by the device. It cannot unlock undocumented earbud controls or read the charging case unless the hardware exposes them.")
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
