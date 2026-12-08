#!/usr/bin/env python3
r"""Generate local music or covers with ACE-Step; no server or API key needed.

Use --dry-run to validate a request without loading the model or writing files.
Choose an output under ignored temp/; existing audio is never overwritten.
Generation uses one worker without automatic retries. Runs above 30 seconds or
with XL require --allow-heavy; avoid concurrent GPU-heavy work.

Рецепт Down Under / 8-bit:
  Turbo, cover-nofsq, 120 секунд, 8 шагов, strength=0.6, seed=43434, без BPM/LM.
  --audio задаёт музыкальный рисунок; CLI вырезает --duration секунд с --start,
  не меняя оригинал. --reference — отдельный мягкий контроль тембров/микса:
  используйте первые 20 секунд той же 8-bit записи. --no-fsq передаёт прямые
  VAE-латенты без FSQ-перекодирования, сохраняя больше деталей исходного звука.

Запуск из корня проекта (выберите новую папку work):
  src="$HOME/Downloads/down under.mp3"
  work="temp/ui-review/music/down-under-next-v1"
  mkdir -p "$work/inputs"
  ffmpeg -nostdin -v error -n -i "$src" -t 20 -map 0:a:0 -map_metadata -1 \
    -ac 2 -ar 48000 -c:a pcm_s16le "$work/inputs/style-20s.wav"
  python3 scripts/music/acestep_music.py cover \
    --audio "$src" --reference "$work/inputs/style-20s.wav" \
    --prompt "8-bit new wave chiptune instrumental with an original catchy syncopated lead melody, different bass phrases and fresh call-and-response motifs. Bright NES/Game Boy pulse waves, triangle-wave bass, crisp short noise-channel drums and lively sequenced chip accompaniment. Keep the reference's upbeat playful energy, groove and retro sound palette, but create a new tune and arrangement rather than quoting its hook. Authentic dry sound-chip timbres throughout." \
    --instrumental --model acestep-v15-turbo --start 0 --duration 120 \
    --steps 8 --strength 0.6 --no-fsq --seed 43434 --timeout 600 \
    --allow-heavy --out "$work/down-under-2min.wav" --dry-run
  --dry-run только проверяет план; уберите его для генерации после проверки RAM.
  --strength — привязка к исходнику, НЕ процент изменений и НЕ сила --reference.
  В MLX ACE v0.1.8 исходник действует int(steps * strength) начальных шагов:
  8/0.6 -> 4 шага. Больше шагов само по себе не гарантирует смену стиля.

Необязательная LoRA (добавьте к generate/cover):
  --lora "$HOME/Downloads/8-bit1.safetensors" --lora-alpha 32 --lora-scale 0.75
  Поддерживаются обычные PEFT A/B-матрицы attention-проекций в .safetensors,
  без DoRA/LoKr/RS-LoRA. На Mac адаптер сливается с весами MLX DiT только в памяти
  изолированного worker; checkpoint и исходный адаптер не изменяются.
  Формула: W' = W + scale * (alpha / rank) * B @ A. Для голого файла alpha
  обязателен: 8-bit1.safetensors не хранит его обучающее значение. В примере
  alpha=32 при rank=32 задаёт нормировку 1, а НЕ подтверждённый параметр обучения.
  --lora-scale управляет адаптером отдельно от --strength (привязки к исходнику).
  --dry-run проверяет также все пары матриц против заголовка локального checkpoint.
  Несовместимые/неполные адаптеры отклоняются, а результат PyTorch-fallback при
  включённой LoRA не публикуется. Фактическое звучание требует прослушивания:
  caption, reference и LoRA не дают жёсткой гарантии chip-only тембров.

Память и результаты:
  На Mac conditioning на CPU, DiT/VAE на MLX, VAE float16, decode chunk=192,
  cache=256 MiB; memory guideline 12 GiB НЕ является жёстким лимитом RAM.
  --allow-heavy лишь разрешает >30 с/XL; watchdog в CLI не встроен. Для длинных
  рендеров используйте внешний контроль: старт при >=20 GiB free+inactive+
  speculative, остановка при <8 GiB или росте swap >512 MiB, опрос каждые 0.5 с.
  Не совмещайте с Godot-диагностикой/Gradio/другими тяжёлыми GPU-задачами;
  чужие процессы не останавливайте. Сначала проверяйте короткий 10–20-секундный
  пример. Один worker запускает ЭТОТ ЖЕ файл через Python ACE; повторов нет.
  WAV/MP3/FLAC сохраняются с JSON параметров/хешей и логом рядом. Для MP3 того же
  WAV используйте FFmpeg, а не новую генерацию. Готовые файлы не перезаписываются,
  музыка в игре не заменяется. 8-bit означает тембры, не разрядность WAV.
"""

from __future__ import annotations

import argparse
from contextlib import ExitStack, contextmanager
from datetime import datetime, timezone
import hashlib
import json
import math
import os
from pathlib import Path
import re
import secrets
import shutil
import signal
import struct
import subprocess
import sys
import tempfile
import time
from typing import BinaryIO

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from project_env import project_settings


MODELS = ("acestep-v15-turbo", "acestep-v15-xl-turbo")
FORMATS = (".wav", ".flac", ".mp3")


class MusicError(Exception):
    pass


def utc_now() -> str:
    return datetime.now(timezone.utc).isoformat()


def bounded_float(value: str, minimum: float, maximum: float) -> float:
    number = float(value)
    if not math.isfinite(number) or not minimum <= number <= maximum:
        raise argparse.ArgumentTypeError(f"Must be between {minimum} and {maximum}.")
    return number


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    for command in ("generate", "cover"):
        sub = commands.add_parser(command, help="New composition." if command == "generate" else "Rearrange source audio / replace lyrics.")
        sub.add_argument("--prompt", help="Desired musical style, instruments and mood.")
        sub.add_argument("--prompt-file", type=Path, action="append", default=[], help="UTF-8 style description; repeat to combine.")
        text = sub.add_mutually_exclusive_group(required=True)
        text.add_argument("--lyrics", help="Exact lyrics, including optional [Verse]/[Chorus] markers.")
        text.add_argument("--lyrics-file", type=Path, help="UTF-8 lyrics; never rewritten by an LM.")
        text.add_argument("--instrumental", action="store_true", help="No vocals or lyrics.")
        sub.add_argument("--reference", type=Path, help="Optional timbre/style reference, NOT a source melody.")
        sub.add_argument("--lora", type=Path, help="Optional local PEFT attention LoRA .safetensors; applied to native MLX DiT on Mac, never to checkpoint files.")
        sub.add_argument("--lora-alpha", type=lambda value: bounded_float(value, 0.0001, 4096), help="Required with --lora: explicit alpha, not inferable from bare A/B weights. alpha=rank gives normalization 1.")
        sub.add_argument("--lora-scale", type=lambda value: bounded_float(value, 0, 2), help="Adapter multiplier, 0..2 (default: 1 with --lora); distinct from cover --strength.")
        sub.add_argument("--out", type=Path, required=True, help="New .wav, .flac or .mp3; existing files are never overwritten.")
        sub.add_argument("--ace-root", type=Path, help="ACE-Step checkout containing .venv and checkpoints. Defaults to ACESTEP_ROOT in .env or ~/coding/ace.")
        sub.add_argument("--model", choices=MODELS, default=MODELS[0])
        sub.add_argument("--duration", type=lambda value: bounded_float(value, 10, 600), help="Seconds; default 20 (or shorter source). Cover input is actually trimmed. Above 30 requires --allow-heavy.")
        sub.add_argument("--allow-heavy", action="store_true", help="Explicitly allow >30 seconds or XL: high unified-memory use, may cause swapping. Do not run other GPU-heavy tasks.")
        sub.add_argument("--seed", type=int, help="0..4294967295; randomly chosen and recorded when omitted.")
        sub.add_argument("--bpm", type=int, help="Optional tempo, 30..300.")
        sub.add_argument("--language", default="ru", help="Vocal language code (default: ru).")
        sub.add_argument("--steps", type=int, choices=range(1, 21), default=8, help="Turbo diffusion steps; recommended/default: 8. More steps do not guarantee a style change.")
        sub.add_argument("--timeout", type=lambda value: bounded_float(value, 1, 86400), default=1800, help="Whole worker timeout in seconds; no automatic retries.")
        sub.add_argument("--dry-run", action="store_true", help="Validate and print the plan; no model, network or file writes. Audio inspection requires ffprobe.")
        if command == "cover":
            sub.add_argument("--audio", type=Path, required=True, help="Source song whose timing/melody guide the cover.")
            sub.add_argument("--start", type=lambda value: bounded_float(value, 0, 86400), default=0, help="Source excerpt start in seconds.")
            sub.add_argument("--strength", type=lambda value: bounded_float(value, 0, 1), default=0.6, help="Source adherence, NOT amount of change (default: 0.6).")
            sub.add_argument("--no-fsq", action="store_true", help="Keep more source detail; may also retain old vocals/style.")
    return parser.parse_args(argv)


def file_hash(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def safetensors_header(path: Path) -> dict:
    """Inspect local tensor metadata with stdlib only; never deserialize pickle."""
    size = path.stat().st_size
    with path.open("rb") as handle:
        prefix = handle.read(8)
        length = struct.unpack("<Q", prefix)[0] if len(prefix) == 8 else 0
        if not 0 < length <= min(size - 8, 16 * 1024 ** 2):
            raise MusicError(f"Invalid safetensors header: {path}")
        header = json.loads(handle.read(length))
    if not isinstance(header, dict):
        raise MusicError(f"Invalid safetensors metadata: {path}")
    widths = {"F64": 8, "F32": 4, "F16": 2, "BF16": 2, "I64": 8, "I32": 4,
              "I16": 2, "I8": 1, "U64": 8, "U32": 4, "U16": 2, "U8": 1, "BOOL": 1}
    intervals: list[tuple[int, int]] = []
    try:
        for name, tensor in header.items():
            if name == "__metadata__":
                continue
            start, end = tensor["data_offsets"]
            shape = tensor["shape"]
            if (not isinstance(shape, list) or any(type(dim) is not int or dim < 0 for dim in shape)
                    or type(start) is not int or type(end) is not int
                    or not 0 <= start <= end <= size - 8 - length
                    or end - start != math.prod(shape) * widths[tensor["dtype"]]):
                raise ValueError("Invalid tensor shape/offsets")
            intervals.append((start, end))
        intervals.sort()
        if (not intervals or intervals[0][0] != 0 or intervals[-1][1] != size - 8 - length
                or any(left[1] != right[0] for left, right in zip(intervals, intervals[1:]))):
            raise ValueError("Incomplete/overlapping tensor data")
    except (KeyError, TypeError, ValueError) as exc:
        raise MusicError(f"Invalid or incomplete safetensors: {path}: {exc}") from exc
    return {name: tensor for name, tensor in header.items() if name != "__metadata__"}


def lora_pairs(tensors: dict) -> list[tuple[str, str, str, int]]:
    """Map a strict subset of ordinary PEFT A/B weights to MLX linear weights."""
    modules: dict = {}
    pattern = (r"base_model\.model\.(?:decoder\.)?(layers\.\d+\.(?:self_attn|cross_attn)\."
               r"(?:q_proj|k_proj|v_proj|o_proj))\.lora_([AB])(?:\.default)?\.weight")
    for name, tensor in tensors.items():
        match = re.fullmatch(pattern, name)
        if match is None or tensor["dtype"] not in ("F32", "F16", "BF16"):
            raise MusicError(f"Unsupported LoRA tensor {name}; only ordinary PEFT attention A/B weights are supported.")
        target, side = match.groups()
        pair = modules.setdefault(target + ".weight", {})
        if side in pair:
            raise MusicError(f"Duplicate LoRA matrix for {target}: {side}")
        pair[side] = name
    pairs: list[tuple[str, str, str, int]] = []
    for target, pair in sorted(modules.items()):
        if set(pair) != {"A", "B"}:
            raise MusicError(f"Incomplete LoRA A/B pair for {target}")
        a, b = tensors[pair["A"]]["shape"], tensors[pair["B"]]["shape"]
        if len(a) != 2 or len(b) != 2 or min(*a, *b) <= 0 or a[0] != b[1]:
            raise MusicError(f"Incompatible LoRA A/B shapes for {target}: {a}, {b}")
        pairs.append((target, pair["A"], pair["B"], a[0]))
    if not pairs:
        raise MusicError("LoRA has no supported matrix pairs.")
    return pairs


def prepare_lora(args: argparse.Namespace) -> dict | None:
    if args.lora is None:
        if args.lora_alpha is not None or args.lora_scale is not None:
            raise MusicError("--lora-alpha/--lora-scale require --lora.")
        return None
    if sys.platform != "darwin":
        raise MusicError("This CLI applies LoRA through native MLX on Apple Silicon only.")
    if args.lora_alpha is None:
        raise MusicError("Bare LoRA weights do not establish training alpha. Set --lora-alpha explicitly; alpha=rank gives normalization 1.")
    path = args.lora.expanduser().resolve(strict=True)
    if path.suffix.lower() != ".safetensors" or not path.is_file() or not 0 < path.stat().st_size <= 512 * 1024 ** 2:
        raise MusicError("--lora must be a nonempty .safetensors file of at most 512 MiB (no pickle/DoRA/LoKr).")
    tensors = safetensors_header(path)
    pairs = lora_pairs(tensors)
    checkpoint = args.ace_root.expanduser().resolve() / "checkpoints" / args.model / "model.safetensors"
    base = safetensors_header(checkpoint)
    for target, a, b, _rank in pairs:
        expected = [tensors[b]["shape"][0], tensors[a]["shape"][1]]
        if base.get("decoder." + target, {}).get("shape") != expected:
            raise MusicError(f"LoRA is incompatible with {args.model}: {target}, expected shape {expected}.")
    return {"path": str(path), "sha256": file_hash(path), "bytes": path.stat().st_size,
            "alpha": args.lora_alpha, "alpha_source": "explicit_cli_argument",
            "scale": args.lora_scale if args.lora_scale is not None else 1.0,
            "ranks": sorted({rank for _target, _a, _b, rank in pairs}), "module_count": len(pairs),
            "backend": "native_mlx", "merge": "in_memory_only", "model": args.model}


def apply_mlx_lora(handler, adapter: dict) -> dict:
    """Fuse into the decoder actually used by native MLX diffusion, not Torch."""
    import mlx.core as mx
    from mlx.utils import tree_flatten

    decoder = handler.mlx_decoder
    if not handler.use_mlx_dit or decoder is None:
        raise MusicError("LoRA requires an active native MLX DiT; refusing an unadapted PyTorch fallback.")
    path = Path(adapter["path"])
    if file_hash(path) != adapter["sha256"]:
        raise MusicError("LoRA changed since preflight; refusing to generate.")
    pairs = lora_pairs(safetensors_header(path))
    weights = mx.load(str(path))
    parameters = dict(tree_flatten(decoder.parameters()))
    # Validate every live target before changing any weights; never skip tensors.
    for target, a, b, _rank in pairs:
        base = parameters.get(target)
        if base is None or tuple(base.shape) != (weights[b].shape[0], weights[a].shape[1]):
            raise MusicError(f"LoRA does not match the live MLX decoder: {target}")
    if not bool(mx.all(mx.stack([mx.all(mx.isfinite(value)) for value in weights.values()])).item()):
        raise MusicError("LoRA contains non-finite values.")
    changed = 0
    for target, a, b, rank in pairs:
        base = parameters.pop(target)  # Do not retain an entire second decoder.
        factor = adapter["scale"] * adapter["alpha"] / rank
        delta = weights[b].astype(mx.float32) @ weights[a].astype(mx.float32)
        merged = (base.astype(mx.float32) + factor * delta).astype(base.dtype)
        mx.eval(merged)
        if not bool(mx.all(mx.isfinite(merged)).item()):
            raise MusicError(f"LoRA merge produced non-finite weights: {target}")
        changed += int(bool(mx.any(merged != base).item()))
        decoder.load_weights([(target, merged)], strict=False)
        del base, delta, merged
    if adapter["scale"] > 0 and changed == 0:
        raise MusicError("LoRA had no effect on any decoder weights; refusing to report it as applied.")
    print(f"LoRA fused into native MLX DiT: {len(pairs)} modules, {changed} changed; "
          f"alpha={adapter['alpha']}, scale={adapter['scale']}. Checkpoints unchanged.", flush=True)
    return {"sha256": adapter["sha256"], "module_count": len(pairs), "changed_modules": changed,
            "alpha": adapter["alpha"], "scale": adapter["scale"], "backend": "native_mlx",
            "merge": "in_memory_only"}


def track_mlx_diffusion(handler) -> dict[str, int]:
    """ACE may catch MLX failures without clearing use_mlx_dit; track actual calls."""
    original = handler._mlx_run_diffusion
    calls = {"started": 0, "completed": 0}

    def tracked(*args, **kwargs) -> dict:
        calls["started"] += 1
        result = original(*args, **kwargs)
        calls["completed"] += 1
        return result

    handler._mlx_run_diffusion = tracked
    return calls


def probe_audio(path: Path) -> dict:
    executable = shutil.which("ffprobe")
    if executable is None:
        raise MusicError("Install FFmpeg (including ffprobe): brew install ffmpeg")
    result = subprocess.run([executable, "-v", "error", "-select_streams", "a:0", "-show_entries",
                             "stream=codec_name,sample_rate,channels,duration:format=duration", "-of", "json", str(path)],
                            capture_output=True, text=True, timeout=30, check=False)
    if result.returncode:
        raise MusicError(f"Cannot decode audio {path}: {result.stderr.strip()[:1000]}")
    try:
        data = json.loads(result.stdout)
        stream = data["streams"][0]
        duration = float(stream.get("duration") or data["format"]["duration"])
        rate, channels = int(stream["sample_rate"]), int(stream["channels"])
        if not math.isfinite(duration) or duration <= 0 or rate <= 0 or channels <= 0:
            raise ValueError("Invalid audio metadata")
    except (ValueError, KeyError, IndexError, TypeError):
        raise MusicError(f"No valid audio stream/duration in {path}.") from None
    return {"duration": duration, "sample_rate": rate, "channels": channels, "codec": stream["codec_name"]}


def load_audio(path: Path) -> dict:
    path = path.expanduser().resolve(strict=True)
    if not path.is_file() or not 0 < path.stat().st_size <= 300 * 1024 * 1024:
        raise MusicError(f"Expected a nonempty local audio file of at most 300 MiB: {path}")
    return {"path": str(path), "sha256": file_hash(path), "bytes": path.stat().st_size, **probe_audio(path)}


def prepare(args: argparse.Namespace) -> dict:
    adapter = prepare_lora(args)
    parts = [path.expanduser().read_text(encoding="utf-8").strip() for path in args.prompt_file]
    if args.prompt:
        parts.append(args.prompt.strip())
    prompt = "\n\n".join(part for part in parts if part)
    if not 0 < len(prompt) <= 4096:
        raise MusicError("Provide --prompt and/or --prompt-file, totaling 1..4096 characters.")
    lyrics = args.lyrics_file.expanduser().read_text(encoding="utf-8") if args.lyrics_file else args.lyrics
    lyrics = "[Instrumental]" if args.instrumental else (lyrics or "").strip()
    if not 0 < len(lyrics) <= 4096:
        raise MusicError("Lyrics must contain 1..4096 characters, or use --instrumental.")
    seed = args.seed if args.seed is not None else secrets.randbits(32)
    if not 0 <= seed <= 4294967295:
        raise MusicError("--seed must be between 0 and 4294967295.")
    if args.bpm is not None and not 30 <= args.bpm <= 300:
        raise MusicError("--bpm must be between 30 and 300.")
    output = args.out.expanduser().absolute()
    if output.suffix.lower() not in FORMATS:
        raise MusicError("--out must end in .wav, .flac or .mp3.")
    paths = {"output": str(output), "metadata": str(output) + ".json", "log": str(output) + ".log"}
    for name in paths.values():
        path = Path(name)
        if path.exists() or path.is_symlink():
            raise MusicError(f"Refusing to overwrite {path}. Choose a new versioned filename.")
    sources: dict = {}
    if args.reference:
        sources["reference"] = load_audio(args.reference)
    duration = args.duration if args.duration is not None else 20.0
    task = "text2music"
    clip: dict = {}
    if args.command == "cover":
        sources["audio"] = load_audio(args.audio)
        remaining = sources["audio"]["duration"] - args.start
        duration = args.duration if args.duration is not None else min(20.0, remaining)
        if not 10 <= duration <= 600 or duration > remaining + 0.05:
            raise MusicError("Cover excerpt must be 10..600 seconds and fit inside the source; set --start/--duration.")
        clip = {"start": args.start, "duration": duration}
        task = "cover-nofsq" if args.no_fsq else "cover"
    if (duration > 30 or args.model == "acestep-v15-xl-turbo") and not args.allow_heavy:
        raise MusicError("Long audio / XL can exhaust unified memory. Start with 10..20 seconds on Turbo. "
                         "Use --allow-heavy only after checking system memory; avoid concurrent Godot/GPU tests.")
    params = {"task_type": task, "caption": prompt, "lyrics": lyrics, "instrumental": args.instrumental,
              "vocal_language": "unknown" if args.instrumental else args.language, "duration": duration,
              "bpm": args.bpm, "seed": seed, "inference_steps": args.steps, "guidance_scale": 1.0,
              "shift": 3.0, "dcw_enabled": False, "thinking": False, "use_cot_metas": False,
              "use_cot_caption": False, "use_cot_language": False,
              "audio_cover_strength": args.strength if args.command == "cover" else 1.0}
    record = {"status": "dry_run" if args.dry_run else "prepared", "started_at": utc_now(), "command": args.command,
            "engine": {"root": str(args.ace_root.expanduser().resolve()), "model": args.model},
            "parameters": params, "sources": sources, "clip": clip,
            "heavy_generation_acknowledged": args.allow_heavy,
             "audio_format": output.suffix.lower()[1:], "timeout_seconds": args.timeout, **paths}
    if adapter is not None:
        record["lora"] = adapter
    return record


def validate_engine(record: dict) -> Path:
    root = Path(record["engine"]["root"])
    python = root / ".venv/bin/python"
    if not python.is_file() or not (root / "acestep/inference.py").is_file():
        raise MusicError(f"ACE-Step checkout / .venv not found at {root}. Set --ace-root or ACESTEP_ROOT.")
    for directory in (record["engine"]["model"], "vae", "Qwen3-Embedding-0.6B"):
        folder = root / "checkpoints" / directory
        if not (folder / "config.json").is_file() or not any(folder.glob("*.safetensors")):
            raise MusicError(f"Missing local checkpoint: {folder}. Download it separately; this CLI does not install models.")
    if shutil.which("ffmpeg") is None:
        raise MusicError("Install FFmpeg: brew install ffmpeg")
    return python


@contextmanager
def engine_lock(root: Path):
    """One CLI worker per checkout, including invocations from other projects."""
    import fcntl

    directory = root / ".cache"
    directory.mkdir(exist_ok=True)
    # Keep the inode after releasing the lock: unlinking allows concurrent owners.
    with (directory / "panda-music.lock").open("ab") as handle:
        try:
            fcntl.flock(handle.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise MusicError("Another music CLI worker is using this ACE-Step checkout. Wait for it to finish.") from None
        try:
            yield
        finally:
            fcntl.flock(handle.fileno(), fcntl.LOCK_UN)


def stop_worker(process: subprocess.Popen) -> None:
    for sig in (signal.SIGTERM, signal.SIGKILL):
        if process.poll() is not None:
            return
        if os.name == "posix":
            try:
                os.killpg(process.pid, sig)
            except ProcessLookupError:
                process.wait()
                return
        else:
            process.kill()
        try:
            process.wait(timeout=5)
            return
        except subprocess.TimeoutExpired:
            pass


def run_worker(python: Path, record: dict, stage: Path, log: BinaryIO) -> dict:
    environment = os.environ.copy()
    environment.update({"HF_HUB_OFFLINE": "1", "TRANSFORMERS_OFFLINE": "1", "HF_HUB_DISABLE_TELEMETRY": "1",
                        "TOKENIZERS_PARALLELISM": "false", "PYTHONDONTWRITEBYTECODE": "1",
                        "ACESTEP_PROJECT_ROOT": record["engine"]["root"],
                        "ACESTEP_CHECKPOINTS_DIR": str(Path(record["engine"]["root"]) / "checkpoints"),
                        "ACESTEP_VAE_CHECKPOINT": "official"})
    worker = Path(__file__).resolve()
    process = subprocess.Popen([str(python), str(worker), "--worker", str(stage)], cwd=record["engine"]["root"],
                               env=environment, stdin=subprocess.PIPE, stdout=log, stderr=subprocess.STDOUT,
                               text=True, start_new_session=True)
    try:
        process.communicate(json.dumps(record, ensure_ascii=False), timeout=record["timeout_seconds"])
    except (subprocess.TimeoutExpired, KeyboardInterrupt):
        stop_worker(process)
        raise
    if process.returncode:
        raise MusicError(f"ACE-Step worker exited with {process.returncode}; see {record['log']}. No retry was made.")
    result_path = stage / "result.json"
    if not result_path.is_file():
        raise MusicError("Worker did not return result.json; inspect the log.")
    result = json.loads(result_path.read_text(encoding="utf-8"))
    generated = Path(result["path"]).resolve(strict=True)
    if not generated.is_relative_to(stage.resolve()) or not generated.is_file() or generated.stat().st_size == 0:
        raise MusicError("Worker returned an invalid output path.")
    expected = record["parameters"]["duration"]
    actual = probe_audio(generated)
    if abs(actual["duration"] - expected) > max(1.0, expected * 0.05):
        raise MusicError(f"Output duration {actual['duration']:.2f}s does not match requested {expected:.2f}s.")
    return {**result, "path": str(generated), "audio": actual}


def write_record(handle, record: dict) -> None:
    handle.seek(0)
    json.dump(record, handle, ensure_ascii=False, indent=2)
    handle.write("\n")
    handle.truncate()
    handle.flush()


def run(args: argparse.Namespace) -> dict:
    record = prepare(args)
    if args.dry_run:
        print(json.dumps(record, ensure_ascii=False, indent=2))
        return record
    python = validate_engine(record)
    output = Path(record["output"])
    output.parent.mkdir(parents=True, exist_ok=True)
    reserved: list[Path] = []
    started = time.monotonic()
    try:
        with ExitStack() as stack:
            stack.enter_context(engine_lock(Path(record["engine"]["root"])))
            handles: dict = {}
            try:
                for name, mode in (("output", "xb"), ("metadata", "x"), ("log", "xb")):
                    path = Path(record[name])
                    handles[name] = stack.enter_context(path.open(mode, **({"encoding": "utf-8"} if mode == "x" else {})))
                    reserved.append(path)
            except OSError:
                for path in reserved:
                    path.unlink()  # Only files this invocation exclusively created, before any work.
                raise
            record["status"] = "running"
            write_record(handles["metadata"], record)
            print(f"Generating ONE local track: {record['engine']['model']}, seed {record['parameters']['seed']}.\n"
                  f"Output: {output}\nLog: {record['log']}\nAutomatic retries: disabled.", flush=True)
            try:
                with tempfile.TemporaryDirectory(prefix=f".{output.stem}-", dir=output.parent) as directory:
                    result = run_worker(python, record, Path(directory), handles["log"])
                    with Path(result.pop("path")).open("rb") as source:
                        shutil.copyfileobj(source, handles["output"])
                    handles["output"].flush()
                    record["result"] = result
                    record["output_sha256"] = file_hash(output)
                    record["output_bytes"] = output.stat().st_size
                    record["status"] = "succeeded"
            except (MusicError, OSError, ValueError, KeyError, subprocess.TimeoutExpired, KeyboardInterrupt) as exc:
                record["status"] = "interrupted" if isinstance(exc, KeyboardInterrupt) else "failed"
                record["error"] = str(exc)
                raise
            finally:
                record["finished_at"] = utc_now()
                record["elapsed_seconds"] = round(time.monotonic() - started, 3)
                write_record(handles["metadata"], record)
    finally:
        if output in reserved and output.exists() and output.stat().st_size == 0:
            output.unlink()
    print(f"Saved {output}\nMetadata: {record['metadata']}")
    return record


def generate(record: dict, stage: Path) -> dict:
    """Run only in the isolated worker using the ACE checkout's Python."""
    root = Path(record["engine"]["root"])
    sys.path.insert(0, str(root))
    os.environ["TOKENIZERS_PARALLELISM"] = "false"
    from acestep.handler import AceStepHandler
    from acestep.inference import GenerationConfig, GenerationParams, generate_music
    from acestep.constants import TASK_INSTRUCTIONS
    from acestep.model_downloader import DEFAULT_VAE_VARIANT, check_main_model_exists, check_model_exists

    checkpoints = root / "checkpoints"
    if not check_main_model_exists(checkpoints) or not check_model_exists(record["engine"]["model"], checkpoints):
        raise RuntimeError("Required checkpoints are incomplete. Download models separately; automatic downloads are disabled.")
    params = dict(record["parameters"])
    if "reference" in record["sources"]:
        params["reference_audio"] = record["sources"]["reference"]["path"]
    if "audio" in record["sources"]:
        excerpt = stage / "source.wav"
        subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-n", "-ss", str(record["clip"]["start"]),
                        "-i", record["sources"]["audio"]["path"], "-t", str(record["clip"]["duration"]),
                        "-map", "0:a:0", "-ac", "2", "-ar", "48000", "-c:a", "pcm_s16le", str(excerpt)],
                       check=True, timeout=60)
        params["src_audio"] = str(excerpt)
    params["instruction"] = TASK_INSTRUCTIONS[params["task_type"]]
    handler = AceStepHandler()
    # MLX runs DiT/VAE on GPU; avoid duplicating Torch-side Metal allocations.
    device = "cpu" if sys.platform == "darwin" else "auto"
    status, success = handler.initialize_service(project_root=str(root), config_path=record["engine"]["model"],
                                                 device=device, use_flash_attention=False, compile_model=False,
                                                 offload_to_cpu=False, use_mlx_dit=True, vae_checkpoint=DEFAULT_VAE_VARIANT)
    print(status, flush=True)
    if not success:
        raise RuntimeError(f"Model initialization failed: {status}")
    adapter_result = apply_mlx_lora(handler, record["lora"]) if record.get("lora") else None
    adapted_decoder = handler.mlx_decoder if adapter_result is not None else None
    diffusion_calls = track_mlx_diffusion(handler) if adapter_result is not None else None
    handler.mlx_vae_chunk_size = 192
    config = GenerationConfig(batch_size=1, use_random_seed=False, seeds=[params["seed"]],
                              audio_format=record["audio_format"], mp3_bitrate="192k")
    result = generate_music(handler, None, params=GenerationParams(**params), config=config, save_dir=str(stage))
    if adapter_result is not None and (not handler.use_mlx_dit or handler.mlx_decoder is not adapted_decoder
            or diffusion_calls["completed"] == 0 or diffusion_calls["completed"] != diffusion_calls["started"]):
        raise MusicError("MLX DiT fell back or was replaced after applying LoRA; no unadapted output will be published.")
    if not result.success or len(result.audios) != 1:
        raise RuntimeError(f"Generation failed: {result.error or result.status_message}")
    audio = result.audios[0]
    if not audio.get("path"):
        raise RuntimeError("ACE-Step returned no saved audio path.")
    # Never serialize tensors, latent caches, or temporary input paths.
    actual = {key: value for key, value in audio.get("params", {}).items()
              if isinstance(value, (str, int, float, bool, type(None))) and key not in ("src_audio", "reference_audio")}
    if adapter_result is not None:
        # ACE's PEFT registry describes the untouched Torch decoder, not fused MLX.
        for key in ("lora_loaded", "use_lora", "lora_scale", "lora_weights_hash"):
            actual.pop(key, None)
    output = {"path": str(Path(audio["path"]).resolve()), "sample_rate": audio.get("sample_rate"),
             "parameters": actual, "backend": {"device": str(handler.device),
             "mlx_dit": handler.use_mlx_dit, "mlx_vae": handler.use_mlx_vae, "mlx_vae_chunk_size": 192}}
    if adapter_result is not None:
        adapter_result["completed_mlx_diffusion_calls"] = diffusion_calls["completed"]
        output["lora"] = adapter_result
    return output


def worker_main(stage: Path) -> int:
    record = json.load(sys.stdin)
    stage = stage.resolve(strict=True)
    mx = None
    if sys.platform == "darwin":
        import mlx.core as mx

        mx.set_cache_limit(256 * 1024 ** 2)
        # Guideline only, not a hard process/system memory cap.
        mx.set_memory_limit(12 * 1024 ** 3)
        os.environ["ACESTEP_MLX_VAE_FP16"] = "1"
    result = generate(record, stage)
    if mx is not None:
        result["memory"] = {"mlx_peak_bytes": mx.get_peak_memory(), "mlx_cache_limit_bytes": 256 * 1024 ** 2,
                            "mlx_memory_guideline_bytes": 12 * 1024 ** 3, "vae_precision": "float16"}
    (stage / "result.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return 0


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    try:
        if args.ace_root is None:
            args.ace_root = Path(project_settings("ACESTEP_ROOT").get("ACESTEP_ROOT") or "~/coding/ace")
        run(args)
    except KeyboardInterrupt:
        print("Interrupted; worker stopped. Inspect the metadata/log before retrying.", file=sys.stderr)
        return 130
    except (MusicError, OSError, ValueError, KeyError, subprocess.TimeoutExpired) as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--worker":
        sys.exit(worker_main(Path(sys.argv[2])))
    sys.exit(main())
