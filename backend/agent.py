"""LiveKit voice AI agent.

A worker process that joins LiveKit rooms and runs a real-time
STT -> LLM -> TTS voice pipeline.

This uses **LiveKit Inference**: the STT/LLM/TTS calls are routed through
LiveKit Cloud and authenticated with your LiveKit credentials, so you do NOT
need an OpenAI/Deepgram/Cartesia key — only LIVEKIT_URL / LIVEKIT_API_KEY /
LIVEKIT_API_SECRET. (Model usage is metered/billed by LiveKit.)

Run it:
    python agent.py download-files   # one-time: fetch VAD + turn-detector models
    python agent.py console          # talk to it in your terminal (no iOS needed)
    python agent.py dev              # connect to LiveKit and serve real rooms

Docs: https://docs.livekit.io/agents/start/voice-ai/
"""

import logging

from dotenv import load_dotenv
from livekit import agents
from livekit.agents import Agent, AgentSession, RoomInputOptions, inference
from livekit.plugins import silero
from livekit.plugins.turn_detector.multilingual import MultilingualModel

load_dotenv(".env")

logger = logging.getLogger("voice-agent")


class Assistant(Agent):
    def __init__(self) -> None:
        super().__init__(
            instructions=(
                "You are a friendly, helpful voice assistant created with LiveKit. "
                "Your responses are spoken aloud, so keep them concise and "
                "conversational. Avoid markdown, lists, or any formatting that "
                "does not read well out loud."
            )
        )


def prewarm(proc: agents.JobProcess) -> None:
    """Load the (heavy) VAD model once per worker process, before any job."""
    proc.userdata["vad"] = silero.VAD.load()


async def entrypoint(ctx: agents.JobContext) -> None:
    """Called for every room the worker is dispatched to."""
    session = AgentSession(
        # All three route through the LiveKit Inference gateway — no provider
        # API keys needed. See available models with `python agent.py` or the
        # docs; swap the model strings freely (e.g. "openai/gpt-4.1",
        # "cartesia/sonic-3", "assemblyai/universal-streaming").
        stt=inference.STT(model="deepgram/nova-3", language="multi"),
        llm=inference.LLM(model="openai/gpt-4.1-mini"),
        tts=inference.TTS(model="cartesia/sonic-2"),
        vad=ctx.proc.userdata["vad"],
        # Detects end-of-turn semantically instead of on silence alone.
        turn_detection=MultilingualModel(),
    )

    # --- Alternative: bring-your-own provider keys (needs OPENAI_API_KEY) ---
    # from livekit.plugins import openai
    # session = AgentSession(
    #     stt=openai.STT(model="whisper-1"),
    #     llm=openai.LLM(model="gpt-4o-mini"),
    #     tts=openai.TTS(voice="ash"),
    #     vad=ctx.proc.userdata["vad"],
    #     turn_detection=MultilingualModel(),
    # )

    await session.start(
        room=ctx.room,
        agent=Assistant(),
        room_input_options=RoomInputOptions(),
    )

    # Connect to the room and greet the user first.
    await ctx.connect()
    await session.generate_reply(
        instructions="Greet the user warmly and briefly ask how you can help."
    )


if __name__ == "__main__":
    agents.cli.run_app(
        agents.WorkerOptions(entrypoint_fnc=entrypoint, prewarm_fnc=prewarm)
    )
