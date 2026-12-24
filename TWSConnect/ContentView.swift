
import SwiftUI
import CoreBluetooth

struct ContentView: View {
    @StateObject private var bluetooth = BluetoothManager()
    @State private var showConnectionPopup = false

    private let background = Color(red: 0.025, green: 0.035, blue: 0.065)
    private let panel = Color(red: 0.075, green: 0.095, blue: 0.145)
    private let accent = Color(red: 0.25, green: 0.72, blue: 1.0)

    var body: some View {
        NavigationView {
            ZStack {
                background.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 19) {
                        header
                        deviceCard
                        batteryPanel
                        audioPanel
                        scannerPanel
                        diagnosticsPanel
                        footer
                    }
                    .padding(.horizontal, 17)
                    .padding(.top, 12)
                    .padding(.bottom, 35)
                }

                if showConnectionPopup {
                    connectionPopup
                        .transition(.opacity.combined(with: .scale(scale: 0.92)))
                        .zIndex(10)
                }
            }
            .navigationBarHidden(true)
        }
        .navigationViewStyle(.stack)
        .preferredColorScheme(.dark)
        .onAppear {
            bluetooth.refreshAudioRoute()
            if bluetooth.isBluetoothAudioConnected {
                showConnectionPopup = true
            }
        }
        .onChange(of: bluetooth.isBluetoothAudioConnected) { connected in
            withAnimation(.spring(response: 0.48, dampingFraction: 0.82)) {
                showConnectionPopup = connected
            }
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 5) {
                Text("TWS CONNECT")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .tracking(3)
                    .foregroundColor(accent)

                Text("Your sound.")
                    .font(.system(size: 31, weight: .bold, design: .rounded))
                    .foregroundColor(.white)

                Text("A better way to connect.")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white.opacity(0.48))
            }

            Spacer()

            ZStack {
                Circle()
                    .fill(accent.opacity(0.12))
                    .frame(width: 53, height: 53)
                Circle()
                    .stroke(accent.opacity(0.3), lineWidth: 1)
                    .frame(width: 53, height: 53)
                Image(systemName: "waveform")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundColor(accent)
            }
        }
        .padding(.vertical, 9)
    }

    private var deviceCard: some View {
        VStack(spacing: 13) {
            HStack {
                Label("MY DEVICE", systemImage: "dot.radiowaves.left.and.right")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.8)
                    .foregroundColor(.white.opacity(0.55))

                Spacer()

                HStack(spacing: 6) {
                    Circle()
                        .fill(bluetooth.isBluetoothAudioConnected ? Color.green : Color.gray)
                        .frame(width: 7, height: 7)

                    Text(bluetooth.isBluetoothAudioConnected ? "CONNECTED" : "NOT CONNECTED")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(1)
                        .foregroundColor(bluetooth.isBluetoothAudioConnected ? .green : .white.opacity(0.5))
                }
            }

            CaseArtwork()
                .frame(height: 205)
                .padding(.top, 5)

            Text(bluetooth.audioOutputName ?? "TWS Wireless Earbuds")
                .font(.system(size: 21, weight: .bold, design: .rounded))
                .foregroundColor(.white)

            Text(bluetooth.isBluetoothAudioConnected
                 ? "Connected to iPhone audio"
                 : "Connect your earbuds in Bluetooth Settings")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.white.opacity(0.48))
                .multilineTextAlignment(.center)

            HStack(spacing: 8) {
                deviceTag("LEFT BUD", value: "--")
                deviceTag("RIGHT BUD", value: "--")
                deviceTag("CASE", value: "--")
            }
            .padding(.top, 5)

            Text("Individual battery readings appear when supported by your earbuds.")
                .font(.system(size: 9))
                .foregroundColor(.white.opacity(0.35))
                .multilineTextAlignment(.center)
        }
        .padding(17)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.12, green: 0.19, blue: 0.29),
                    panel,
                    Color(red: 0.055, green: 0.075, blue: 0.12)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 27)
                .stroke(Color.white.opacity(0.09), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 27))
    }

    private func deviceTag(_ title: String, value: String) -> some View {
        VStack(spacing: 5) {
            Text(title)
                .font(.system(size: 8, weight: .bold))
                .tracking(0.8)
                .foregroundColor(.white.opacity(0.42))

            Text(value)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundColor(.white.opacity(0.7))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.045))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var batteryPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeading("BATTERY", subtitle: "Live accessory information", icon: "battery.100")

            if let level = bluetooth.batteryLevel {
                HStack(spacing: 20) {
                    LiquidBatteryView(level: level)
                        .frame(width: 112, height: 155)

                    VStack(alignment: .leading, spacing: 9) {
                        Text("ACCESSORY BATTERY")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(1.2)
                            .foregroundColor(accent)

                        Text("\(level)%")
                            .font(.system(size: 35, weight: .bold, design: .rounded))
                            .foregroundColor(.white)

                        Text("Reported by the connected BLE accessory. This reading is not identified as left, right or case battery.")
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.48))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
            } else {
                HStack(spacing: 13) {
                    Image(systemName: "battery.0percent")
                        .font(.system(size: 32))
                        .foregroundColor(accent)

                    VStack(alignment: .leading, spacing: 5) {
                        Text("Battery data unavailable")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)

                        Text("Waiting for a supported battery report from the earbuds.")
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.48))
                    }
                }
                .padding(.vertical, 12)
            }
        }
        .padding(17)
        .background(panel)
        .clipShape(RoundedRectangle(cornerRadius: 23))
    }

    private var audioPanel: some View {
        VStack(alignment: .leading, spacing: 13) {
            sectionHeading("CONNECTION", subtitle: "iPhone Bluetooth audio route", icon: "bluetooth")

            HStack(spacing: 12) {
                Image(systemName: bluetooth.isBluetoothAudioConnected
                      ? "checkmark.circle.fill" : "info.circle.fill")
                    .font(.system(size: 25))
                    .foregroundColor(bluetooth.isBluetoothAudioConnected ? .green : accent)

                VStack(alignment: .leading, spacing: 4) {
                    Text(bluetooth.isBluetoothAudioConnected
                         ? "Audio is connected" : "No active Bluetooth audio")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)

                    Text(bluetooth.audioOutputName ?? "Connect through iPhone Settings")
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.48))
                }

                Spacer()
            }

            if let type = bluetooth.audioOutputType {
                Text("PROFILE  \(type)")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundColor(accent.opacity(0.8))
            }

            Text("TWS Connect monitors the actual iPhone audio output. BLE diagnostics are a separate connection.")
                .font(.system(size: 10))
                .foregroundColor(.white.opacity(0.38))
        }
        .padding(17)
        .background(panel)
        .clipShape(RoundedRectangle(cornerRadius: 23))
    }

    private var scannerPanel: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                sectionHeading("BLE SCANNER", subtitle: "Optional hardware inspection", icon: "dot.radiowaves.left.and.right")
                Spacer()

                Button(bluetooth.isScanning ? "STOP" : "SCAN") {
                    bluetooth.isScanning ? bluetooth.stopScan() : bluetooth.scan()
                }
                .font(.system(size: 11, weight: .heavy))
                .foregroundColor(accent)
            }

            if bluetooth.isScanning {
                HStack(spacing: 8) {
                    ProgressView().accentColor(accent)
                    Text("Searching for BLE devices…")
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.6))
                }
            }

            if bluetooth.devices.isEmpty {
                Text("No BLE devices listed. Scan to discover nearby BLE hardware.")
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.45))
            } else {
                ForEach(bluetooth.devices, id: \.identifier) { device in
                    Button {
                        bluetooth.connect(to: device)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "headphones")
                                .foregroundColor(accent)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(device.name ?? "Unnamed device")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.white)

                                Text(device.identifier.uuidString)
                                    .font(.system(size: 8, design: .monospaced))
                                    .foregroundColor(.white.opacity(0.35))
                                    .lineLimit(1)
                            }

                            Spacer()

                            if bluetooth.connectingPeripheralID == device.identifier {
                                ProgressView().accentColor(accent)
                            } else {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(.white.opacity(0.4))
                            }
                        }
                        .padding(11)
                        .background(Color.white.opacity(0.045))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(PlainButtonStyle())
                    .disabled(bluetooth.connectingPeripheralID != nil)
                }
            }

            if bluetooth.connectingPeripheralID != nil {
                Button(action: bluetooth.cancelConnection) {
                    Label("Cancel BLE connection", systemImage: "xmark.circle")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.orange)
                }
            }
        }
        .padding(17)
        .background(panel)
        .clipShape(RoundedRectangle(cornerRadius: 23))
    }

    private var diagnosticsPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeading("DIAGNOSTICS", subtitle: "Bluetooth hardware details", icon: "waveform.path.ecg")

            Text(bluetooth.bluetoothState)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(accent)

            if let name = bluetooth.connectedName {
                Text("BLE device: \(name)")
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.65))

                Button(action: bluetooth.disconnect) {
                    Label("Disconnect BLE diagnostic session", systemImage: "xmark.circle")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.red)
                }
            }

            if bluetooth.details.isEmpty {
                Text("Diagnostic logs will appear here after scanning or connecting to a BLE device.")
                    .font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.4))
            } else {
                ForEach(Array(bluetooth.details.enumerated()), id: \.offset) { item in
                    Text(item.element)
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundColor(.white.opacity(0.65))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(17)
        .background(panel)
        .clipShape(RoundedRectangle(cornerRadius: 23))
    }

    private var connectionPopup: some View {
        ZStack {
            Color.black.opacity(0.72)
                .ignoresSafeArea()
                .onTapGesture {
                    withAnimation { showConnectionPopup = false }
                }

            VStack(spacing: 15) {
                HStack {
                    Text("TWS CONNECT")
                        .font(.system(size: 10, weight: .heavy))
                        .tracking(2)
                        .foregroundColor(accent)

                    Spacer()

                    Button {
                        withAnimation { showConnectionPopup = false }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 21))
                            .foregroundColor(.white.opacity(0.5))
                    }
                }

                CaseArtwork()
                    .frame(height: 150)

                Text("Connected")
                    .font(.system(size: 25, weight: .bold, design: .rounded))
                    .foregroundColor(.white)

                Text(bluetooth.audioOutputName ?? "Your earbuds are ready")
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.55))

                HStack(spacing: 8) {
                    Image(systemName: "bluetooth")
                    Text("Connected to iPhone audio")
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.green)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Color.green.opacity(0.1))
                .clipShape(Capsule())

                Button {
                    withAnimation { showConnectionPopup = false }
                } label: {
                    Text("DONE")
                        .font(.system(size: 12, weight: .heavy))
                        .tracking(1.5)
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(accent)
                        .clipShape(Capsule())
                }
                .padding(.top, 5)
            }
            .padding(22)
            .frame(maxWidth: 340)
            .background(
                LinearGradient(
                    colors: [
                        Color(red: 0.12, green: 0.18, blue: 0.27),
                        Color(red: 0.045, green: 0.06, blue: 0.1)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 27)
                    .stroke(accent.opacity(0.35), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 27))
            .shadow(color: accent.opacity(0.18), radius: 25)
            .padding(25)
        }
    }

    private var footer: some View {
        Text("TWS CONNECT • BUILT FOR YOUR SOUND\nBattery readings and device controls depend on hardware support.")
            .font(.system(size: 9, weight: .medium))
            .tracking(0.5)
            .foregroundColor(.white.opacity(0.3))
            .multilineTextAlignment(.center)
            .padding(.top, 5)
    }

    private func sectionHeading(_ title: String, subtitle: String, icon: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(accent)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 11, weight: .heavy))
                    .tracking(1.4)
                    .foregroundColor(.white)

                Text(subtitle)
                    .font(.system(size: 9))
                    .foregroundColor(.white.opacity(0.4))
            }
        }
    }
}

// MARK: - Charging case artwork

private struct CaseArtwork: View {
    @State private var glow = false

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.cyan.opacity(glow ? 0.13 : 0.07))
                .frame(width: 190, height: 150)
                .blur(radius: 28)

            Ellipse()
                .fill(Color.black.opacity(0.35))
                .frame(width: 190, height: 22)
                .blur(radius: 12)
                .offset(y: 82)

            // Open charging case lid
            RoundedRectangle(cornerRadius: 28)
                .fill(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.95),
                            Color(red: 0.65, green: 0.73, blue: 0.82)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 174, height: 65)
                .overlay(
                    RoundedRectangle(cornerRadius: 28)
                        .stroke(Color.white.opacity(0.9), lineWidth: 1)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 23)
                        .fill(Color(red: 0.18, green: 0.23, blue: 0.3))
                        .padding(7)
                )
                .rotation3DEffect(.degrees(-13), axis: (x: 1, y: 0, z: 0))
                .offset(y: -49)

            // Charging case body
            RoundedRectangle(cornerRadius: 30)
                .fill(
                    LinearGradient(
                        colors: [
                            Color.white,
                            Color(red: 0.78, green: 0.84, blue: 0.91),
                            Color(red: 0.55, green: 0.63, blue: 0.73)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 190, height: 91)
                .overlay(
                    RoundedRectangle(cornerRadius: 30)
                        .stroke(Color.white.opacity(0.9), lineWidth: 1)
                )
                .overlay(alignment: .top) {
                    Capsule()
                        .fill(Color.black.opacity(0.12))
                        .frame(width: 156, height: 3)
                        .offset(y: 9)
                }
                .overlay(alignment: .bottom) {
                    Capsule()
                        .fill(Color.white.opacity(0.9))
                        .frame(width: 25, height: 5)
                        .padding(.bottom, 12)
                }
                .offset(y: 29)

            // Two earbuds
            EarbudArtwork()
                .frame(width: 45, height: 91)
                .rotationEffect(.degrees(-18))
                .offset(x: -39, y: -26)

            EarbudArtwork()
                .frame(width: 45, height: 91)
                .rotationEffect(.degrees(18))
                .offset(x: 39, y: -26)

            Circle()
                .fill(Color.cyan.opacity(glow ? 0.95 : 0.45))
                .frame(width: 5, height: 5)
                .shadow(color: .cyan, radius: 8)
                .offset(y: 66)
        }
        .frame(maxWidth: .infinity)
        .onAppear {
            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) {
                glow.toggle()
            }
        }
    }
}

private struct EarbudArtwork: View {
    var body: some View {
        ZStack(alignment: .top) {
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [.white, Color(red: 0.72, green: 0.79, blue: 0.87)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: 13, height: 59)
                .overlay(
                    Capsule().stroke(Color.white.opacity(0.8), lineWidth: 0.7)
                )
                .offset(y: 28)

            Ellipse()
                .fill(
                    LinearGradient(
                        colors: [.white, Color(red: 0.78, green: 0.84, blue: 0.91)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 36, height: 42)

            Circle()
                .fill(Color(red: 0.28, green: 0.34, blue: 0.42))
                .frame(width: 9, height: 9)
                .offset(y: 13)

            Capsule()
                .fill(Color.white.opacity(0.65))
                .frame(width: 4, height: 22)
                .offset(x: -3, y: 37)
        }
        .shadow(color: .black.opacity(0.22), radius: 4, y: 3)
    }
}

// MARK: - Animated liquid battery

private struct LiquidBatteryView: View {
    let level: Int
    @State private var phase: CGFloat = 0

    private var safeLevel: CGFloat {
        CGFloat(max(0, min(level, 100))) / 100
    }

    private var liquidColor: Color {
        if level <= 15 { return .red }
        if level <= 30 { return .orange }
        return Color(red: 0.05, green: 0.78, blue: 1.0)
    }

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color.white.opacity(0.035))

                GeometryReader { geometry in
                    LiquidWave(level: safeLevel, phase: phase)
                        .fill(
                            LinearGradient(
                                colors: [
                                    liquidColor.opacity(0.55),
                                    liquidColor,
                                    liquidColor.opacity(0.75)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 13))
                        .padding(3)
                }

                RoundedRectangle(cornerRadius: 16)
                    .stroke(liquidColor.opacity(0.9), lineWidth: 2)
            }
            .frame(width: 83, height: 112)
            .overlay(alignment: .top) {
                Capsule()
                    .fill(liquidColor)
                    .frame(width: 27, height: 6)
                    .offset(y: -4)
            }
            .shadow(color: liquidColor.opacity(0.28), radius: 12)

            Text(level <= 15 ? "LOW BATTERY" : "LIQUID LEVEL")
                .font(.system(size: 8, weight: .heavy))
                .tracking(0.8)
                .foregroundColor(liquidColor)
        }
        .onAppear {
            withAnimation(.linear(duration: 2.2).repeatForever(autoreverses: false)) {
                phase = .pi * 2
            }
        }
    }
}

private struct LiquidWave: Shape {
    var level: CGFloat
    var phase: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(level, phase) }
        set {
            level = newValue.first
            phase = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let width = rect.width
        let height = rect.height
        let surface = height * (1 - level)

        path.move(to: CGPoint(x: 0, y: height))
        path.addLine(to: CGPoint(x: 0, y: surface))

        for x in stride(from: CGFloat(0), through: width, by: 1) {
            let relativeX = x / max(width, 1)
            let wave = sin(relativeX * .pi * 2 + phase) * 3
            let foam = sin(relativeX * .pi * 4 + phase * 1.4) * 1.2
            path.addLine(to: CGPoint(x: x, y: surface + wave + foam))
        }

        path.addLine(to: CGPoint(x: width, y: height))
        path.closeSubpath()
        return path
    }
}
