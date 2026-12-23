# TWS Connect

A native SwiftUI companion and Bluetooth LE diagnostic app for iPhone. The interface uses a dark premium theme and white earbud styling.

## What works in this first version

- Scans nearby Bluetooth Low Energy (BLE) peripherals.
- Lists discovered BLE devices.
- Connects to a selected BLE peripheral.
- Discovers GATT services and characteristics.
- Reads/notifies the standard BLE Battery Service characteristic (0x2A19) when the device exposes it.
- Shows characteristic read/write/notify capabilities.

## Important hardware limitation

Your supplied generic TWS manual documents Bluetooth 5.3 and classic audio profiles (A2DP, HFP, HSP and AVRCP), but does not document a custom BLE control protocol. Many earbuds use classic Bluetooth for audio and may not advertise a BLE GATT interface. If the earbuds do not appear in this scanner, that does **not** mean Bluetooth audio is broken; it means this CoreBluetooth scanner cannot see them as BLE peripherals.

This app does not pretend to control ANC, transparency, touch gestures, firmware or charging-case battery. Those features require a documented or reverse-engineered vendor protocol and hardware support. The EQ in a future release can only affect audio routed through an app-owned audio player, not all iPhone audio globally.

## Build locally (optional)

Requires macOS, Xcode and XcodeGen:

```bash
brew install xcodegen
xcodegen generate
xcodebuild -project TWSConnect.xcodeproj \
  -scheme TWSConnect \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO build
```

## GitHub Actions: automatic IPA and Release

1. Create a GitHub repository.
2. Upload/push all files from this project to the `main` branch.
3. In GitHub, open **Settings → Actions → General → Workflow permissions**.
4. Enable **Read and write permissions** for `GITHUB_TOKEN`.
5. Push to `main` or run **Actions → TWS Connect - Build IPA and Release → Run workflow**.

After a successful build, the workflow:
- creates an unsigned IPA,
- uploads the IPA and SHA256 file as a workflow artifact,
- creates and pushes a version tag such as `v1.0.12.1`,
- publishes a GitHub Release with both files attached.

The workflow runs on pushes to `main` and manual dispatch. Pushing the generated tag does not trigger another build.

## Installing with Sideloadly

Download `TWSConnect-unsigned.ipa` from the GitHub Release and use Sideloadly to sign/install it with a signing method available to you. The IPA is unsigned; it is not an unlimited or permanent signature. Apple signing limits still apply.

## Project details

- Display name: TWS Connect
- Bundle identifier: `com.celo10862.twsconnect`
- Deployment target: iOS 15.0
- Language: Swift 5.9
- Project generation: XcodeGen
