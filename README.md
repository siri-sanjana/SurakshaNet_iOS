# SurakshaNet iOS

Automatic safety alert app that fuses audio emotion, motion patterns, and location context to compute a risk score and escalate to contacts without user intervention.

## Features
- Real-time risk scoring with fused signals: audio, motion, location.
- Threat levels: LOW, MEDIUM, HIGH, CRITICAL (`SurakshaNet/AlertSystem.swift:119–129`).
- Automatic escalation: sends SMS then calls contacts sequentially (25s timeout per contact).
- Shortcuts integration for silent SMS/calls. Names configurable in `Info.plist`.
- SOS action: immediate help trigger from the main screen.
- Manage emergency contacts, account display name, alert history (scrollable), and logout.
- Clean SMS format with clickable Apple Maps link.

## Requirements
- macOS with Xcode 15+.
- CocoaPods installed (`gem install cocoapods`).
- iOS device recommended (audio capture on Simulator is limited).

## Setup
1. Clone the repo:
   ```bash
   git clone https://github.com/siri-sanjana/SurakshaNet_iOS.git
   cd SurakshaNet_iOS
   ```
2. Install dependencies:
   ```bash
   pod install
   ```
3. Open the workspace:
   ```bash
   open SurakshaNet.xcworkspace
   ```
4. In Xcode:
   - Select a device or simulator.
   - Under Targets → Signing & Capabilities, set your Team for device builds.
   - Build and run.

## iOS Shortcuts
- Create these Shortcuts on your iPhone:
  - SMS: `SendEmergency-SMS`
  - Call: `EmergencyCall`
- Input JSON the app sends:
  ```json
  { "numbers": ["9360445442"], "message": "<formatted text>" }
  ```
- The SMS Shortcut should iterate over `numbers` and send `message` silently.
- Calls are initiated via `x-success=tel://<number>` so it dials automatically after SMS.
- Names are configurable in `Info.plist` keys:
  - `SMSShortcutName`, `CallShortcutName` (`SurakshaNet/Info.plist:57–60`).

## Message Format
Example SMS text produced by `createAlertMessage` (`SurakshaNet/AlertSystem.swift:309–316`):
```
Thilak is in danger
danger level: high (79%)
current location: 10.90, 76.90
time: 3:29pm
map: https://maps.apple.com/?ll=10.902948,76.899244
```
- Links are unescaped and clickable. URL building: `SurakshaNet/AlertSystem.swift:336–344`.

## Sequential Escalation
- For HIGH/CRITICAL alerts and SOS:
  - SMS to first contact → auto-dial → if unanswered after ~25s, proceed to next.
- Implementation: `escalateSequentially` and `escalateNext` (`SurakshaNet/AlertSystem.swift:544–563`).

## Permissions
- Microphone and location permissions are requested on launch (`SurakshaNet/ContentView.swift:134–141`).
- Audio session hardened for capture: `.playAndRecord` + tap on input node (`SurakshaNet/Pipelines/AudioPipeline.swift:33–54`).

## Risk Score & Fusion
- Audio emotions posted via `NotificationCenter` (`SurakshaNet/Pipelines/AudioPipeline.swift:105–115`).
- ViewModel updates `audioFear`/`audioPanic` and refreshes risk (`SurakshaNet/SurakshaNetViewModel.swift:78–86`).
- Fusion math and thresholds: `SurakshaNet/FusionEngine.swift:85–98` and `SurakshaNet/AlertSystem.swift:119–129`.

## Optional: Audio Model
- Place `audio_emotion.tflite` in the app bundle to enable ML-based emotion detection.
- If missing, a heuristic runs instead (`SurakshaNet/Pipelines/AudioPipeline.swift:91–115`, `228–260`).

## Troubleshooting
- Icon not updating: uninstall the app and reinstall; asset catalog is under `Assets.xcassets/AppIcon.appiconset`.
- Shortcuts “file doesn’t exist”: the app tries name variants and both URL schemes (`shortcuts://run-shortcut` and `shortcuts://x-callback-url/run-shortcut`), see `SurakshaNet/AlertSystem.swift:230–249`.
- Audio not recording: ensure mic permission is granted and test on a real device.

## Security & Privacy
- No secrets are stored in source. Webhook URL is optional (`Info.plist:55–56`).
- SMS/calls are initiated on-device. Apple Maps links use coordinates only.

## License
- Personal project for safety assistance. Review local regulations for automated calling/messaging.