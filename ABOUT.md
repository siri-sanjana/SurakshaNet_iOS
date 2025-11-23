# About SurakshaNet

SurakshaNet is an iOS app designed to automatically assess personal safety and escalate alerts to trusted contacts without requiring user interaction.

## Purpose
- Detect distress using on-device signals (audio emotion, motion anomalies, context).
- Compute a risk score and classify threat level.
- Escalate via SMS and phone call sequentially to ensure help reaches someone.

## Architecture
- MVVM:
  - View: `SurakshaNet/ContentView.swift` — UI, SOS, history/navigation.
  - ViewModel: `SurakshaNet/SurakshaNetViewModel.swift` — orchestrates pipelines, fusion, escalation.
  - Model/Pipelines:
    - Audio: `SurakshaNet/Pipelines/AudioPipeline.swift` — MFCC features, TFLite/heuristics.
    - Motion: `SurakshaNet/Pipelines/MotionPipeline.swift` — fall/shake/sudden-stop/fast-movement.
    - Location: `SurakshaNet/Pipelines/LocationPipeline.swift` — context/time/safety scoring.
  - Fusion: `SurakshaNet/FusionEngine.swift` — combines scores and provides risk/threat level.
  - Alerting: `SurakshaNet/AlertSystem.swift` — message format, sequential escalation, Shortcuts.

## Risk & Threats
- Audio score: combines fear + panic with a sensitivity curve (`FusionEngine.swift:85–98`).
- Motion score: averages detected abnormal patterns (`MotionPipeline.swift:63–95`).
- Context score: time windows + location history (`LocationPipeline.swift:125–143`, `261–274`).
- Threat thresholds: critical/high/medium/low (`AlertSystem.swift:119–129`).

## Escalation
- HIGH/CRITICAL or SOS:
  - SMS to first contact with map link → auto-dial.
  - If not answered, advance every ~25s.
- Shortcuts names configurable via `Info.plist` (`SMSShortcutName`, `CallShortcutName`).
- Optional server webhook (`AlertWebhookURL`) for silent, backend escalation.

## Data & Privacy
- No sensitive keys in source; user data stored locally (UserDefaults).
- Apple Maps links use coordinates only.
- Audio is processed on-device; emotion probabilities are not uploaded.

## Extensibility
- Replace heuristic with a custom audio model: put `audio_emotion.tflite` in bundle.
- Modify SMS format in `createAlertMessage` (`AlertSystem.swift:309–316`).
- Adjust timeouts for sequential calls in `escalateNext` (`AlertSystem.swift:544–563`).

## Icons
- App icon managed via asset catalog `Assets.xcassets/AppIcon.appiconset`.

## Testing
- Use “Immediate Help (SOS)” to simulate escalation.
- Or call `runTestScenario()` (`SurakshaNetViewModel.swift:330–341`).