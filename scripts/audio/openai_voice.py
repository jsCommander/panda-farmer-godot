#!/usr/bin/env python3
"""Record one word or short phrase with OpenAI Shimmer (Python 3.11+)."""

from __future__ import annotations

import argparse
import array
import asyncio
import base64
from decimal import Decimal
import hashlib
import json
from pathlib import Path
import re
import ssl
import sys
from typing import Any, BinaryIO
import unicodedata
from urllib.parse import urlencode

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from project_env import project_settings


MODEL = "gpt-realtime-2.1-mini"
VOICE = "shimmer"
API_URL = "wss://api.openai.com/v1/realtime"
SAMPLE_RATE = 24_000
SAMPLE_BYTES = 2
MAX_OUTPUT_TOKENS = 256
MAX_AUDIO_SECONDS = 10
MAX_TEXT_CHARACTERS = 200
TIMEOUT_SECONDS = 90
TRIM_THRESHOLD_DBFS = -50.0
PEAK_DBFS = -3.0
LEADING_MARGIN_SECONDS = 0.08
TRAILING_MARGIN_SECONDS = 0.12
OGG_COMPRESSION_LEVEL = 0.5
PRICES = {
    "input_text": Decimal("0.60"),
    "cached_input_text": Decimal("0.06"),
    "output_text": Decimal("2.40"),
    "input_audio": Decimal("10.00"),
    "cached_input_audio": Decimal("0.30"),
    "output_audio": Decimal("20.00"),
}


class VoiceError(Exception):
    pass


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--text", required=True, help="Exact English or Georgian word/phrase to pronounce.")
    parser.add_argument("--out", type=Path, required=True, help="New .ogg file. Existing files are never overwritten.")
    return parser.parse_args()


def redact(message: str, key: str) -> str:
    if key:
        message = message.replace(key, "[REDACTED]")
    return re.sub(r"\bsk-[A-Za-z0-9_.*-]+", "[REDACTED]", message)


def normalized_text(text: str) -> list[str]:
    return re.findall(r"[^\W_]+", unicodedata.normalize("NFC", text).casefold())


def price_usage(usage: dict[str, Any]) -> dict[str, Any]:
    inputs = usage["input_token_details"]
    outputs = usage["output_token_details"]
    cached = inputs.get("cached_tokens_details", {})
    counts = {
        "input_text": inputs["text_tokens"] - cached.get("text_tokens", 0),
        "cached_input_text": cached.get("text_tokens", 0),
        "output_text": outputs["text_tokens"],
        "input_audio": inputs["audio_tokens"] - cached.get("audio_tokens", 0),
        "cached_input_audio": cached.get("audio_tokens", 0),
        "output_audio": outputs["audio_tokens"],
    }
    if inputs.get("image_tokens", 0) or any(value < 0 for value in counts.values()):
        raise VoiceError("Unexpected billing breakdown for a text-only pronunciation request.")
    cost = sum((Decimal(count) * PRICES[name] / 1_000_000 for name, count in counts.items()), Decimal(0))
    return {"usd": str(cost), "billed_token_counts": counts,
            "basis": "API usage multiplied by published standard rates; not an invoice or account debit."}


async def record_pcm(text: str, key: str, report: dict[str, Any]) -> bytes:
    import aiohttp
    import certifi

    language = "Georgian (ka-GE)" if re.search(r"[ა-ჰ]", text) else "English (en-US)"
    session = {
        "type": "realtime", "output_modalities": ["audio"],
        "instructions": (
            "Record one vocabulary pronunciation for a children's learning game. "
            "Speak exactly the user's text once, and nothing else. No greeting, explanation, "
            "translation, spelling or repetition. Do not break words into syllables or "
            "give a phonetic transcription. Keep the audio transcript in the exact original "
            "spelling of the user's text. Use a warm, calm, clear teaching voice "
            f"at a natural pace. The text is in {language}; use native pronunciation."
        ),
        "max_output_tokens": MAX_OUTPUT_TOKENS,
        "audio": {"input": {"turn_detection": None},
                  "output": {"format": {"type": "audio/pcm", "rate": SAMPLE_RATE}, "voice": VOICE}},
    }
    pcm = bytearray()
    cancelled = False
    url = API_URL + "?" + urlencode({"model": MODEL})
    async with asyncio.timeout(TIMEOUT_SECONDS):
        async with aiohttp.ClientSession() as client:
            async with client.ws_connect(url, headers={"Authorization": "Bearer " + key},
                                         ssl=ssl.create_default_context(cafile=certifi.where()),
                                         max_msg_size=8 * 1024 * 1024) as socket:
                async for message in socket:
                    if message.type != aiohttp.WSMsgType.TEXT:
                        raise VoiceError("WebSocket closed without final usage; billing is unconfirmed.")
                    event = json.loads(message.data)
                    kind = event["type"]
                    if kind == "session.created":
                        await socket.send_json({"type": "session.update", "session": session})
                    elif kind == "session.updated":
                        if event["session"]["audio"]["output"]["voice"] != VOICE:
                            raise VoiceError("The service did not select the requested voice.")
                        await socket.send_json({"type": "conversation.item.create", "item": {
                            "type": "message", "role": "user", "content": [{"type": "input_text", "text": text}]}})
                        await socket.send_json({"type": "response.create"})
                    elif kind == "response.output_audio.delta":
                        pcm.extend(base64.b64decode(event["delta"], validate=True))
                        if len(pcm) > SAMPLE_RATE * SAMPLE_BYTES * MAX_AUDIO_SECONDS and not cancelled:
                            await socket.send_json({"type": "response.cancel"})
                            cancelled = True
                    elif kind == "response.output_audio_transcript.done":
                        report["transcript"] = event["transcript"]
                    elif kind == "error":
                        raise VoiceError("API error: " + redact(json.dumps(event["error"], ensure_ascii=False), key))
                    elif kind == "response.done":
                        response = event["response"]
                        report["response_id"] = response["id"]
                        report["usage"] = response.get("usage")
                        if report["usage"] is not None:
                            report["cost"] = price_usage(report["usage"])
                        if response["status"] != "completed" or cancelled:
                            raise VoiceError(f"Response ended {response['status']}.")
                        if not pcm or len(pcm) % SAMPLE_BYTES:
                            raise VoiceError("Missing or unaligned PCM audio in the completed response.")
                        return bytes(pcm)
    raise VoiceError("Connection ended without response.done; final usage is unconfirmed.")


def prepare_pcm(pcm: bytes) -> tuple[bytes, dict[str, Any]]:
    samples = array.array("h")
    samples.frombytes(pcm)
    if sys.byteorder != "little":
        samples.byteswap()
    threshold = 32767 * 10 ** (TRIM_THRESHOLD_DBFS / 20)
    active = [index for index, value in enumerate(samples) if abs(value) >= threshold]
    if not active:
        raise VoiceError("The recording is silent.")
    leading = round(SAMPLE_RATE * LEADING_MARGIN_SECONDS)
    trailing = round(SAMPLE_RATE * TRAILING_MARGIN_SECONDS)
    trimmed = samples[max(0, active[0] - leading):min(len(samples), active[-1] + trailing + 1)]
    peak = max(abs(value) for value in trimmed)
    gain = 32767 * 10 ** (PEAK_DBFS / 20) / peak
    normalized = array.array("h", [0] * leading)
    normalized.extend(round(value * gain) for value in trimmed)
    normalized.extend([0] * trailing)
    details = {"raw_seconds": len(samples) / SAMPLE_RATE, "seconds": len(normalized) / SAMPLE_RATE,
               "normalization_gain": gain}
    if sys.byteorder != "little":
        normalized.byteswap()
    return normalized.tobytes(), details


def write_ogg(pcm: bytes, handle: BinaryIO) -> None:
    import soundfile

    samples = array.array("h")
    samples.frombytes(pcm)
    if sys.byteorder != "little":
        samples.byteswap()
    soundfile.write(handle, samples, SAMPLE_RATE, format="OGG", subtype="VORBIS",
                    compression_level=OGG_COMPRESSION_LEVEL)


async def generate(text: str, output: Path, key: str) -> None:
    text = text.strip()
    output = output.expanduser().absolute()
    if not 0 < len(text) <= MAX_TEXT_CHARACTERS:
        raise VoiceError(f"Provide 1–{MAX_TEXT_CHARACTERS} characters: one word or short phrase.")
    if output.suffix.lower() != ".ogg":
        raise VoiceError("--out must end in .ogg.")
    if output.exists() or output.is_symlink():
        raise VoiceError(f"Refusing to overwrite {output}.")
    if not key:
        raise VoiceError("Set OPENAI_API_KEY in the project's .env, never in arguments or source files.")
    # Check dependencies before reserving files or sending a paid request.
    try:
        import aiohttp  # noqa: F401
        import certifi  # noqa: F401
        import soundfile
    except ImportError as exc:
        raise VoiceError("Install the generation dependencies: python3 -m pip install aiohttp certifi 'soundfile>=0.13'") from exc
    if not soundfile.check_format("OGG", "VORBIS"):
        raise VoiceError("The installed soundfile/libsndfile does not support OGG Vorbis.")
    output.parent.mkdir(parents=True, exist_ok=True)
    saved = False
    report: dict[str, Any] = {"model": MODEL, "voice": VOICE, "text": text, "output": str(output), "status": "failed"}
    # Reserve the file and verify local encoding before the paid request.
    with output.open("xb") as audio_handle:
        try:
            write_ogg(b"\0\0" * 2400, audio_handle)
            audio_handle.seek(0)
            audio_handle.truncate()
            try:
                pcm = await record_pcm(text, key, report)
                if normalized_text(report.get("transcript", "")) != normalized_text(text):
                    raise VoiceError(f"Transcript differs from the requested text: {report.get('transcript')!r}.")
                normalized, details = prepare_pcm(pcm)
                report["audio"] = details
                write_ogg(normalized, audio_handle)
                audio_handle.flush()
                report["output_bytes"] = output.stat().st_size
                report["output_sha256"] = hashlib.sha256(output.read_bytes()).hexdigest()
                report["status"] = "succeeded"
                saved = True
            except BaseException as exc:
                report["error"] = redact(str(exc), key)
                raise
            finally:
                # The caller can retain usage without extra files beside the requested OGG.
                print(json.dumps(report, ensure_ascii=False), flush=True)
        finally:
            if not saved:
                output.unlink()  # Only the file exclusively created by this invocation.


def main() -> int:
    args = parse_args()
    key: str = ""
    try:
        key = project_settings("OPENAI_API_KEY").get("OPENAI_API_KEY", "").strip()
        asyncio.run(generate(args.text, args.out, key))
    except KeyboardInterrupt:
        print("Interrupted. A submitted request may still be billed; check its usage before retrying.", file=sys.stderr)
        return 130
    except Exception as exc:
        print("Error: " + redact(str(exc), key) + " No automatic retry was made.", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
