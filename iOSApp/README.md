# Speak — iOS app

SwiftUI app (MVVM, iOS 16+) for talking with the AI voice tutor.

## Open & run

```bash
cd iOSApp
xcodegen generate      # regenerates Speak.xcodeproj from project.yml
open Speak.xcodeproj
```
Pick an iPhone simulator and press ⌘R. (The `.xcodeproj` is generated from
`project.yml`; edit the yml, not the project, when changing build settings.)

> No XcodeGen? `brew install xcodegen`. Or create a new SwiftUI app in Xcode
> (iOS 16 target) and drag the `Speak/` source folders in — the Info.plist keys
> below must be set either way.

## Flow

1. **HomeView** shows a microphone button.
2. Tapping it presents **TopicInputView** as a sheet.
3. The user types a topic and taps **Start Conversation**, which passes the
   topic up and dismisses the sheet.
4. **HomeViewModel** calls the backend `GET /token` through the networking layer,
   then pushes a `ConversationSession` onto the navigation stack.
5. **ConversationView** (the talking screen) appears, showing the running
   transcript from both the user and the tutor.

## Structure (MVVM)

```
Speak/
  App/          SpeakApp.swift             @main entry
  Models/       TokenResponse.swift        backend payload
                TranscriptMessage.swift    one transcript line (user / tutor)
                ConversationSession.swift  topic + connection (navigation value)
                ConversationSummary.swift  saved history record + recap
  Networking/   AppConfig.swift            base URL (change for device vs simulator)
                APIError.swift             typed errors
                APIClient.swift            async URLSession wrapper (GET + POST)
                TokenService.swift         GET /token
                SummaryService.swift       POST /summary (LLM recap)
  Persistence/  ConversationHistoryStore.swift  JSON file store in Documents
  ViewModels/   HomeViewModel.swift        mic tap, token fetch, navigation, history
                TopicInputViewModel.swift  topic text, suggestions, validation
                ConversationViewModel.swift LiveKit room, transcript, save on end
                HistoryViewModel.swift     loads saved conversations
  Views/        HomeView.swift             mic button, status, History button
                TopicInputView.swift       topic sheet + suggested-topic chips
                ConversationView.swift     talking screen (transcript + controls)
                HistoryView.swift          list of past conversations
                HistoryDetailView.swift    recap + full transcript
```

### Conversation history
When a conversation ends, `ConversationViewModel` POSTs the transcript to the
backend `/summary` endpoint for an LLM-written recap (falling back to a local
recap if offline), then saves it via `ConversationHistoryStore` (JSON in the
app's Documents directory). The **History** button on the home screen lists them.

The networking layer is protocol-backed (`APIClientProtocol`, `TokenServicing`)
so view models can be unit-tested with mocks.

## Dependencies

Added via Swift Package Manager (declared in `project.yml`, resolved by
`xcodegen generate`):

- **LiveKit Swift SDK** — `github.com/livekit/client-sdk-swift`, pinned to
  **2.14.1** (the newest release compatible with Xcode 16.2 / Swift tools 6.0;
  2.15.0+ needs Xcode 16.3+). Bump the `exactVersion` in `project.yml` when you
  upgrade Xcode.

## Configuration

- Backend URL lives in `Networking/AppConfig.swift`.
  - **Simulator:** `http://localhost:8080` works as-is.
  - **Physical device:** change it to your Mac's LAN IP, e.g.
    `http://192.168.1.50:8080` (`ipconfig getifaddr en0`).
- `Info.plist` already sets `NSMicrophoneUsageDescription`,
  `NSAllowsLocalNetworking` (plain-HTTP local dev), and `UIBackgroundModes: audio`.

## Voice (LiveKit) — how it works

`ConversationViewModel` owns a LiveKit `Room`:

1. `start()` calls `room.connect(url:token:)` with `session.connection`, then
   `room.localParticipant.setMicrophone(enabled: true)`.
2. It conforms to `RoomDelegate` and implements
   `room(_:participant:trackPublication:didReceiveTranscriptionSegments:)`.
   Segments from the **local** participant become `.user` lines; segments from
   the remote **agent** become `.tutor` lines. They're upserted by segment id so
   streaming partials update in place.
3. The control bar mutes/unmutes the mic and ends the call (`room.disconnect()`).

> **Microphone needs a real device or a Simulator with a working input.** The
> Simulator uses the Mac's mic. On first launch iOS prompts for mic permission.
> Make sure the backend token server **and** the agent worker (`python agent.py
> dev`) are both running, or the room will have no tutor to talk to.
