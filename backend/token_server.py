"""REST token server for the iOS app.

The iOS client cannot hold the LiveKit API secret, so it asks this service for a
short-lived access token. The response shape matches LiveKit's example/sandbox
token servers, so it drops straight into the LiveKit Swift SDK samples.

Run it:
    python token_server.py
    # or: uvicorn token_server:app --host 0.0.0.0 --port 8080

Endpoints:
    GET /health
    GET /token?identity=<optional>&room=<optional>
"""

import json
import os
import uuid
from datetime import timedelta

import openai
from dotenv import load_dotenv
from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from livekit import api
from pydantic import BaseModel

load_dotenv(".env")

LIVEKIT_URL = os.getenv("LIVEKIT_URL")
LIVEKIT_API_KEY = os.getenv("LIVEKIT_API_KEY")
LIVEKIT_API_SECRET = os.getenv("LIVEKIT_API_SECRET")
TOKEN_TTL_MINUTES = int(os.getenv("TOKEN_TTL_MINUTES", "60"))
# LLM used for conversation summaries, via the LiveKit Inference gateway.
SUMMARY_MODEL = os.getenv("SUMMARY_MODEL", "openai/gpt-4.1-mini")
# LLM used to grammar-check individual user utterances.
GRAMMAR_MODEL = os.getenv("GRAMMAR_MODEL", "openai/gpt-4.1-mini")

app = FastAPI(title="Speak Token Server", version="1.0.0")

# Allow the iOS app (and local tools) to call this from anywhere.
# Tighten allow_origins for production.
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)


class TokenResponse(BaseModel):
    serverUrl: str
    roomName: str
    participantName: str
    participantToken: str


class SummaryMessage(BaseModel):
    role: str  # "user" or "tutor"
    text: str


class SummaryRequest(BaseModel):
    topic: str
    messages: list[SummaryMessage]


class SummaryResponse(BaseModel):
    summary: str


class GrammarRequest(BaseModel):
    text: str
    topic: str | None = None


class GrammarResponse(BaseModel):
    hasIssues: bool
    correction: str
    explanation: str
    # Overall quality of the utterance, 0-100.
    score: int


def _require_config() -> None:
    missing = [
        name
        for name, value in (
            ("LIVEKIT_URL", LIVEKIT_URL),
            ("LIVEKIT_API_KEY", LIVEKIT_API_KEY),
            ("LIVEKIT_API_SECRET", LIVEKIT_API_SECRET),
        )
        if not value
    ]
    if missing:
        raise HTTPException(
            status_code=500,
            detail=f"Server missing required env vars: {', '.join(missing)}",
        )


@app.get("/health")
def health() -> dict:
    return {"status": "ok"}


@app.get("/token", response_model=TokenResponse)
def get_token(identity: str | None = None, room: str | None = None) -> TokenResponse:
    """Issue a join token. Identity and room are auto-generated if omitted."""
    _require_config()

    identity = identity or f"user-{uuid.uuid4().hex[:8]}"
    room = room or f"room-{uuid.uuid4().hex[:8]}"

    token = (
        api.AccessToken(LIVEKIT_API_KEY, LIVEKIT_API_SECRET)
        .with_identity(identity)
        .with_name(identity)
        .with_ttl(timedelta(minutes=TOKEN_TTL_MINUTES))
        .with_grants(api.VideoGrants(room_join=True, room=room))
        .to_jwt()
    )

    return TokenResponse(
        serverUrl=LIVEKIT_URL,
        roomName=room,
        participantName=identity,
        participantToken=token,
    )


def _inference_base_url() -> str:
    """OpenAI-compatible LiveKit Inference gateway."""
    if override := os.getenv("LIVEKIT_INFERENCE_URL"):
        return override
    if ".staging.livekit.cloud" in (LIVEKIT_URL or ""):
        return "https://agent-gateway.staging.livekit.cloud/v1"
    return "https://agent-gateway.livekit.cloud/v1"


def _inference_token() -> str:
    """Short-lived JWT authorizing inference calls, signed with the LiveKit keys."""
    grant = api.access_token.InferenceGrants(perform=True)
    return (
        api.AccessToken(LIVEKIT_API_KEY, LIVEKIT_API_SECRET)
        .with_identity("summary-service")
        .with_inference_grants(grant)
        .with_ttl(timedelta(minutes=10))
        .to_jwt()
    )


@app.post("/summary", response_model=SummaryResponse)
async def summarize(req: SummaryRequest) -> SummaryResponse:
    """Generate a short recap of a finished conversation via the LLM."""
    _require_config()

    if not req.messages:
        return SummaryResponse(summary=f"Started a conversation about “{req.topic}” with no exchanges.")

    transcript = "\n".join(
        f"{'User' if m.role == 'user' else 'Tutor'}: {m.text}" for m in req.messages
    )
    system_prompt = (
        "You are a language-tutoring assistant. Summarize the practice "
        "conversation below in 2-3 short sentences. Focus on what the learner "
        "practiced and how they did. Write in the third person, no markdown."
    )
    user_prompt = f"Topic: {req.topic}\n\nTranscript:\n{transcript}\n\nSummary:"

    client = openai.AsyncOpenAI(api_key=_inference_token(), base_url=_inference_base_url())
    try:
        completion = await client.chat.completions.create(
            model=SUMMARY_MODEL,
            messages=[
                {"role": "system", "content": system_prompt},
                {"role": "user", "content": user_prompt},
            ],
            temperature=0.3,
        )
    except Exception as exc:  # network / gateway / auth errors
        raise HTTPException(status_code=502, detail=f"Summary generation failed: {exc}")
    finally:
        await client.close()

    text = (completion.choices[0].message.content or "").strip()
    if not text:
        raise HTTPException(status_code=502, detail="Model returned an empty summary.")
    return SummaryResponse(summary=text)


@app.post("/grammar", response_model=GrammarResponse)
async def grammar(req: GrammarRequest) -> GrammarResponse:
    """Grammar-check a single learner utterance via the LLM."""
    _require_config()

    text = req.text.strip()
    if not text:
        return GrammarResponse(hasIssues=False, correction="", explanation="", score=100)

    system_prompt = (
        "You are a language tutor checking ONE short utterance from a learner. "
        "A topic line may be provided for context only — never correct it, quote it, "
        "or include it in your output. Assess ONLY the learner's utterance for grammar, "
        "word choice, and naturalness. Respond ONLY with a JSON object with exactly "
        'these keys: "has_issues" (boolean), "correction" (the corrected, natural '
        "version of ONLY the learner's utterance — or the original text if it is already "
        'fine), "explanation" (one short sentence explaining the fix; empty string if no '
        'issues), "score" (integer 0-100 rating overall quality: correctness, fluency, '
        "and naturalness, where 100 is perfect native-like and lower values reflect more "
        "or more serious mistakes). Do not include any text outside the JSON."
    )
    context = f'Topic (context only, do not correct): "{req.topic}"\n' if req.topic else ""
    user_prompt = f"{context}Learner utterance: {text}"

    client = openai.AsyncOpenAI(api_key=_inference_token(), base_url=_inference_base_url())
    try:
        completion = await client.chat.completions.create(
            model=GRAMMAR_MODEL,
            messages=[
                {"role": "system", "content": system_prompt},
                {"role": "user", "content": user_prompt},
            ],
            temperature=0,
            response_format={"type": "json_object"},
        )
    except Exception as exc:  # network / gateway / auth errors
        raise HTTPException(status_code=502, detail=f"Grammar check failed: {exc}")
    finally:
        await client.close()

    raw = (completion.choices[0].message.content or "").strip()
    try:
        data = json.loads(raw)
        score = max(0, min(100, int(data.get("score", 100))))
        return GrammarResponse(
            hasIssues=bool(data.get("has_issues", False)),
            correction=str(data.get("correction") or text),
            explanation=str(data.get("explanation") or ""),
            score=score,
        )
    except (json.JSONDecodeError, ValueError, TypeError):
        # If the model didn't return valid JSON, treat it as no issues.
        return GrammarResponse(hasIssues=False, correction=text, explanation="", score=100)


if __name__ == "__main__":
    import uvicorn

    uvicorn.run(
        app,
        host=os.getenv("TOKEN_SERVER_HOST", "0.0.0.0"),
        port=int(os.getenv("TOKEN_SERVER_PORT", "8080")),
    )
