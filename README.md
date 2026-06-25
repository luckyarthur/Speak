# Speak — LiveKit voice AI tutor

An AI voice-tutor app: talk to an AI language tutor in real time, see a live
transcript, and review LLM-written recaps of past conversations. This repo holds
both halves of the system:

| Part | Folder | Stack |
| --- | --- | --- |
| **Backend** | [`backend/`](backend/) | Python — FastAPI token/summary API + a LiveKit voice agent worker |
| **iOS app** | [`iOSApp/`](iOSApp/) | SwiftUI, MVVM, iOS 16+, LiveKit Swift SDK |

**LiveKit Cloud** sits between them as the realtime media plane.

```
 iOS app ──GET /token──▶ backend/token_server.py ──▶ {serverUrl, room, token}
    │
    └──connect with token──▶ LiveKit Cloud ◀──joins room── backend/agent.py
                                   │
                            voice conversation
```

## Repository layout

```
Speak/
├── backend/            Python backend
│   ├── token_server.py   FastAPI: GET /token, POST /summary, GET /health
│   ├── agent.py          LiveKit voice agent worker (STT → LLM → TTS)
│   ├── requirements.txt
│   └── .env.example      copy to backend/.env and fill in keys
├── iOSApp/             SwiftUI app (see iOSApp/README.md)
│   ├── project.yml       XcodeGen project definition
│   └── Speak/            sources (Models / Networking / Persistence / ViewModels / Views)
└── README.md           this guide
```

## Architecture

**Speak** is a two-tier voice-AI tutoring system: a Python backend and a native
iOS client, with **LiveKit Cloud** as the realtime media plane connecting them.
The **backend** runs two cooperating processes. A stateless **FastAPI token
server** (`token_server.py`) exposes a small REST API — `GET /token` mints
short-lived LiveKit join JWTs (so the iOS app never holds the API secret), and
`POST /summary` generates an LLM recap of a finished conversation; both
authenticate to LiveKit using the project's API key/secret. A separate **LiveKit
agent worker** (`agent.py`, built on `livekit-agents`) registers with LiveKit
Cloud and, via automatic dispatch, joins every room a client opens, running a
streaming STT → LLM → TTS pipeline (Silero VAD + multilingual turn detection) to
actually converse. Crucially, all model inference — STT, LLM, TTS, and the
summary completion — is routed through the **LiveKit Inference gateway** (an
OpenAI-compatible endpoint authed with an `InferenceGrants` JWT), so the whole
system needs only the three `LIVEKIT_*` credentials and no separate provider keys.

The **iOS app** is SwiftUI in strict **MVVM**, targeting iOS 16. Views are thin
and bind to `@MainActor` `ObservableObject` view models (`Home`, `TopicInput`,
`Conversation`, `History`); a **protocol-backed networking layer** (`APIClient` +
`TokenService`/`SummaryService`) isolates all HTTP so view models stay mockable.
The user flow is: tap the mic → enter or pick a topic → the app fetches a token →
it pushes the conversation screen, where `ConversationViewModel` owns a LiveKit
`Room`, publishes the microphone, and renders a live transcript by upserting
`RoomDelegate` transcription segments (local participant → user bubbles, remote
agent → tutor bubbles). A nav-bar toggle controls a **background mode** (scene-
phase observation mutes the mic on lock unless enabled, backed by the `audio`
background capability), and on **End** the view model requests an LLM summary
from the backend (with a local fallback) and persists it through a JSON-file
`ConversationHistoryStore`, surfaced via the **History** screen.

```
┌─────────────┐   GET /token, POST /summary   ┌───────────────────────┐
│   iOS App   │ ────────────────────────────▶ │  FastAPI token server  │
│ (SwiftUI    │ ◀──────────────────────────── │  token_server.py       │
│  MVVM)      │     token / LLM summary        └──────────┬────────────┘
└──────┬──────┘                                           │ Inference gateway
       │ connect(url, token) + mic audio                  │ (JWT-authed)
       ▼                                                   ▼
┌──────────────────────┐   joins room    ┌───────────────────────────────┐
│   LiveKit Cloud      │ ◀────────────── │  Agent worker (agent.py)       │
│ (realtime media SFU) │ ──────────────▶ │  STT → LLM → TTS via Inference  │
└──────────────────────┘   transcripts   └───────────────────────────────┘
```

## Credentials — what you need to provide

**LiveKit Cloud keys only** — free project at https://cloud.livekit.io. Open
**Settings → Keys** and copy:
- `LIVEKIT_URL` (e.g. `wss://your-project.livekit.cloud`)
- `LIVEKIT_API_KEY`
- `LIVEKIT_API_SECRET`

The agent and the summary endpoint use **LiveKit Inference**, so STT/LLM/TTS calls
route through LiveKit and are authenticated by those same credentials — **no
OpenAI/Deepgram/Cartesia key required**. Note: LiveKit Cloud's free tier covers
the realtime *transport*; the model inference itself is metered/billed by LiveKit
(see https://livekit.io/pricing).

> Prefer to pay providers directly / use your own OpenAI account? `backend/agent.py`
> has a commented "bring-your-own keys" block — uncomment it and set
> `OPENAI_API_KEY` in `backend/.env`. Models are swappable too (e.g. `openai/gpt-4.1`,
> `cartesia/sonic-3`) — see the comments.

---

# Part 1 — Run the backend

### Prerequisites
- **Python 3.9+** (`python3 --version`); built and tested on 3.11.
- **[uv](https://docs.astral.sh/uv/)** (recommended) or plain `pip`.
  Install uv: `curl -LsSf https://astral.sh/uv/install.sh | sh`
- A LiveKit Cloud project (the three keys above).

### Step 1 — Install dependencies
```bash
cd backend
uv venv                              # create backend/.venv/
source .venv/bin/activate            # activate it (do this in every new terminal)
uv pip install -r requirements.txt   # agent + token server deps
```

<details>
<summary>Prefer plain pip?</summary>

```bash
cd backend
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```
</details>

### Step 2 — Configure your keys
```bash
cp .env.example .env      # then edit backend/.env and paste your three LIVEKIT_* values
```
`.env` is git-ignored — keep real secrets there, not in `.env.example`.

### Step 3 — Download the agent's model files (one time)
Fetches the Silero VAD + multilingual turn-detector models:
```bash
python agent.py download-files
```

### Step 4 — Start the two processes
The backend is **two programs**. Open **two terminals**, `cd backend` and
`source .venv/bin/activate` in each.

**Terminal 1 — token server (the REST API the iOS app calls):**
```bash
python token_server.py
# -> Uvicorn running on http://0.0.0.0:8080
```

**Terminal 2 — voice agent worker (joins rooms, runs STT→LLM→TTS):**
```bash
python agent.py dev
# -> registered worker  ... waits for rooms to join
```

Leave both running. That's the whole backend.

### Step 5 — Verify it works
From a third terminal, hit the REST API:
```bash
curl http://localhost:8080/health
# {"status":"ok"}

curl "http://localhost:8080/token?identity=rob&room=demo"
# {"serverUrl":"wss://...","roomName":"demo","participantName":"rob","participantToken":"eyJ..."}
```
Or open the interactive docs at <http://localhost:8080/docs>.

To talk to the agent directly from your terminal (uses your Mac's mic/speakers,
no app or phone needed) — a quick way to confirm STT/LLM/TTS work end to end:
```bash
python agent.py console
```

### Backend troubleshooting
- **`Server missing required env vars`** from `/token` → `backend/.env` isn't filled
  in, or you started the server from a different folder. Run it from `backend/`.
- **Agent worker exits / 401** → the three `LIVEKIT_*` values don't match your
  LiveKit project, or `LIVEKIT_URL` is missing the `wss://` scheme.
- **App connects but no tutor replies** → the `agent.py dev` worker isn't running
  (only the token server is). Both must be up.
- **`command not found: python`** → activate the venv first
  (`source .venv/bin/activate`), or use `python3`.
- **Change the port** → set `TOKEN_SERVER_PORT` in `backend/.env` (default `8080`).

---

# Part 2 — Run the iOS app

### Prerequisites
- **macOS + Xcode 16.2** (the LiveKit SDK is pinned to a tools-6.0 release for
  this; see the [iOS README](iOSApp/README.md)). Open Xcode once to install its
  command-line tools.
- **[XcodeGen](https://github.com/yonaskolb/XcodeGen)** to generate the project
  (needs [Homebrew](https://brew.sh)): `brew install xcodegen`.
- **Internet on first build** — Xcode resolves the LiveKit Swift package and
  downloads its WebRTC binary (a few hundred MB), so the first build takes a few
  minutes. The only app dependency is the **LiveKit Swift SDK** (pinned to
  `2.14.1`), declared in `iOSApp/project.yml` and fetched automatically — nothing
  to install by hand.

### Step 1 — Generate & open the project
```bash
cd iOSApp
xcodegen generate          # writes Speak.xcodeproj from project.yml
open Speak.xcodeproj        # Xcode resolves the LiveKit SPM package on open/first build
```

### Step 2 — Point the app at your backend
Backend URL lives in `iOSApp/Speak/Networking/AppConfig.swift`:
- **Simulator:** the default `http://localhost:8080` works as-is.
- **Physical device:** `localhost` won't reach your Mac — use its LAN IP:
  ```bash
  ipconfig getifaddr en0     # e.g. 192.168.1.50  ->  http://192.168.1.50:8080
  ```
  Keep the Mac and phone on the same Wi-Fi.

### Step 3 — Run
Select a simulator or your device and press **⌘R**. iOS prompts for microphone
permission on first launch (tap **Allow**).

> **Mic note:** the iOS Simulator's microphone is unreliable; for a real voice
> test, prefer a physical device. Both the token server **and** `agent.py dev`
> must be running, or the room will have no tutor.

### App flow
Tap the mic → type or pick a **suggested topic** → confirm → the app fetches a
token and opens the **conversation screen** with a live transcript. Controls:
mute, a **background-mode** lock toggle (keep talking when the screen is locked),
and **End** — which generates an LLM recap and saves it to **History** (the
button on the home screen).

More detail (file-by-file MVVM structure, dependencies) is in the
[iOS README](iOSApp/README.md).

### Why MVVM + SwiftUI (vs. UIKit + MVC)

This app uses **MVVM with SwiftUI**. The realistic alternative on iOS is
**UIKit with MVC**. The trade-offs:

| | MVVM + SwiftUI (chosen) | UIKit + MVC |
| --- | --- | --- |
| **UI code** | Declarative; state drives the view, so the live transcript, connection status, mic state, and "Summarizing…" overlay update automatically from `@Published` properties | Imperative; you manually mutate views in delegate callbacks and keep them in sync with state |
| **State flow** | One-way: view model owns state, view observes it — a natural fit for the many async signals here (LiveKit room events, transcription deltas, token fetches) | View controller coordinates model ↔ view by hand; easy to drift out of sync |
| **Testability** | View models are plain objects with injected services (`TokenServicing`, `SummaryServicing`), unit-testable without UI | Logic tends to collect in the view controller ("massive VC"), harder to test in isolation |
| **Boilerplate** | Minimal; less navigation/layout plumbing with `NavigationStack` + sheets | More wiring (storyboards/xibs or manual Auto Layout, delegates, data sources) |
| **Maturity / control** | Newer; some lower-level control (fine-grained audio-session UI, complex custom transitions) is less direct | Battle-tested, exhaustive APIs, precise control over the view lifecycle |
| **Min OS** | Requires iOS 13+ (we target **16** for `NavigationStack` etc.) | Supports much older iOS versions |

**Net:** the app is a reactive, state-heavy voice UI — exactly what SwiftUI's
declarative binding handles cleanly — and MVVM keeps the LiveKit/networking logic
out of the views and testable. The costs we accept are a higher iOS-version floor
and giving up some of UIKit's fine-grained control and longer track record.

---

# REST API reference

### `GET /health`
```json
{ "status": "ok" }
```

### `GET /token`
Query params (both optional — auto-generated if omitted): `identity`, `room`.
```bash
curl "http://localhost:8080/token?identity=rob&room=demo"
```
```json
{
  "serverUrl": "wss://your-project.livekit.cloud",
  "roomName": "demo",
  "participantName": "rob",
  "participantToken": "eyJhbGciOi..."
}
```

### `POST /summary`
LLM recap of a finished conversation (used by the app to save history). Runs
through the LiveKit Inference gateway — no extra API key.
```bash
curl -X POST http://localhost:8080/summary \
  -H "Content-Type: application/json" \
  -d '{"topic":"Ordering coffee","messages":[
        {"role":"tutor","text":"What would you like?"},
        {"role":"user","text":"Un cafe, please."}]}'
```
```json
{ "summary": "The learner practiced ordering coffee in French ..." }
```
Model is configurable via `SUMMARY_MODEL` in `backend/.env` (default `openai/gpt-4.1-mini`).

### `POST /grammar`
Grammar-checks a single user utterance (the app calls this for each finished user
turn and shows the correction under that chat bubble). Also via LiveKit Inference.
```bash
curl -X POST http://localhost:8080/grammar \
  -H "Content-Type: application/json" \
  -d '{"text":"He go to school yesterday and buyed two book","topic":"Daily routine"}'
```
```json
{
  "hasIssues": true,
  "correction": "He went to school yesterday and bought two books.",
  "explanation": "Corrected verb tenses to past tense and pluralized 'book'.",
  "score": 50
}
```
`score` (0-100) rates overall quality; the app shows it as a colored badge on each
user bubble. Model is configurable via `GRAMMAR_MODEL` in `backend/.env` (default
`openai/gpt-4.1-mini`).

## Notes
- The worker uses **automatic dispatch** (no `agent_name` set), so it joins every
  new room. For production you'd typically use explicit dispatch per room.
- Tokens expire after `TOKEN_TTL_MINUTES` (default 60).
- Token-server response field names (`serverUrl`, `roomName`, `participantName`,
  `participantToken`) match LiveKit's Swift SDK samples.
