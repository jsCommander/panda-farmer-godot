#!/usr/bin/env python3
r"""Generate local music or covers with ACE-Step; no server or API key needed.

Рабочий рецепт Down Under (одобрен пользователем на слух 2026-11-19):
  ACE-Step Turbo, cover-nofsq, 120 секунд, 8 шагов, strength=0.6, seed=43434.
  --audio задаёт музыкальный рисунок; CLI вырезает первые --duration секунд
  (или фрагмент с --start), не изменяя оригинал. --reference отдельно задаёт
  тембры/микс: в удачном запуске это первые 20 секунд того же 8-bit референса.
  --no-fsq передаёт прямые VAE-латенты без FSQ-перекодирования. Обычный cover
  в наших тестах терял чиптюн-тембры даже с --reference; raw со strength=0.9
  почти копировал оригинал. 0.6 + raw + отдельный reference дали нужный баланс.
  Это удачный конкретный рецепт, не гарантия стиля для любого исходника.

Повторение из корня проекта (каждый раз выбирайте новую папку work):
  src="$HOME/Downloads/down under.mp3"
  work="releases/ui-review/music/down-under-next-v1"
  mkdir -p "$work/inputs"
  ffmpeg -nostdin -v error -n -i "$src" -t 20 -map 0:a:0 -map_metadata -1 \
    -ac 2 -ar 48000 -c:a pcm_s16le "$work/inputs/style-20s.wav"
  python3 scripts/music/acestep_music.py cover \
    --audio "$src" --reference "$work/inputs/style-20s.wav" \
    --prompt "8-bit new wave chiptune instrumental with an original catchy syncopated lead melody, different bass phrases and fresh call-and-response motifs. Bright NES/Game Boy pulse waves, triangle-wave bass, crisp short noise-channel drums and lively sequenced chip accompaniment. Keep the reference's upbeat playful energy, groove and retro sound palette, but create a new tune and arrangement rather than quoting its hook. Authentic dry sound-chip timbres throughout." \
    --instrumental --model acestep-v15-turbo --start 0 --duration 120 \
    --steps 8 --strength 0.6 --no-fsq --seed 43434 --timeout 600 \
    --allow-heavy --out "$work/down-under-2min.wav" --dry-run
  --dry-run только проверяет план; для генерации убрать его после проверки RAM.
  BPM не переопределяли. LM отключена: caption/lyrics идут в DiT напрямую.
  8-bit здесь означает тембры, а не разрядность WAV (выход: stereo PCM16/48kHz).

Как подбирать параметры:
  strength — привязка к исходнику, НЕ процент изменений и НЕ сила --reference.
  В MLX ACE v0.1.8 исходник действует int(steps * strength) начальных шагов:
  8/0.6 -> 4 шага, 16/0.6 -> 9. Turbo рекомендует 8, CLI допускает 1..20.
  Менять по одному параметру; больше шагов само по себе не гарантирует 8-bit.
  Seed фиксировать, но ACE случайно выбирает окна стилевого референса отдельно:
  побитовая воспроизводимость не обещается. Качество проверяется прослушиванием,
  не наличием слова chiptune в промпте и не chroma-метрикой.
  В штатном API v1.5 нет найденного жёсткого chip-only ограничения: reference,
  caption и LoRA направляют генерацию, но не запрещают другие тембры. Негативный
  lm_negative_prompt здесь не поможет: cover пропускает LM. Квантование весов
  модели до 8 bit тоже не делает музыку чиптюном. Источник и описание должны
  задавать pulse/triangle/noise; новые результаты всё равно отбирать на слух.

Память и результаты:
  Один worker, без автоповторов. Он запускает ЭТОТ ЖЕ файл через Python ACE;
  Torch/MLX импортируются только в дочернем процессе. На Mac conditioning на CPU,
  DiT/VAE на MLX, VAE float16, decode chunk=192, cache=256 MiB; memory guideline
  12 GiB НЕ является жёстким лимитом RAM. --allow-heavy лишь разрешает >30 с/XL.
  В удачном 120-секундном запуске был ВНЕШНИЙ watchdog: старт при >=20 GiB
  free+inactive+speculative, остановка при <8 GiB или росте swap >512 MiB,
  проверка каждые 0.5 с. Этот watchdog НЕ встроен в CLI. Не запускать параллельно
  Godot-диагностики, Gradio или другие тяжёлые GPU-задачи; чужие задачи не убивать.
  У того запуска минимум доступной памяти был 18.107 GiB, рост swap — 0 MiB.
  Одобренный WAV: releases/ui-review/music/down-under-ace-full-2min-v1/down-under-2min.wav
  Рядом JSON с параметрами/хэшами и log. Готовые файлы не перезаписываются,
  игровой звук не меняется. MP3 того же рендера сделан отдельно через FFmpeg.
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
import secrets
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from typing import BinaryIO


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
        sub.add_argument("--out", type=Path, required=True, help="New .wav, .flac or .mp3; existing files are never overwritten.")
        sub.add_argument("--ace-root", type=Path, default=Path(os.environ.get("ACESTEP_ROOT", "~/coding/ace")), help="ACE-Step checkout containing .venv and checkpoints.")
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
    return {"status": "dry_run" if args.dry_run else "prepared", "started_at": utc_now(), "command": args.command,
            "engine": {"root": str(args.ace_root.expanduser().resolve()), "model": args.model},
            "parameters": params, "sources": sources, "clip": clip,
            "heavy_generation_acknowledged": args.allow_heavy,
            "audio_format": output.suffix.lower()[1:], "timeout_seconds": args.timeout, **paths}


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
    handler.mlx_vae_chunk_size = 192
    config = GenerationConfig(batch_size=1, use_random_seed=False, seeds=[params["seed"]],
                              audio_format=record["audio_format"], mp3_bitrate="192k")
    result = generate_music(handler, None, params=GenerationParams(**params), config=config, save_dir=str(stage))
    if not result.success or len(result.audios) != 1:
        raise RuntimeError(f"Generation failed: {result.error or result.status_message}")
    audio = result.audios[0]
    if not audio.get("path"):
        raise RuntimeError("ACE-Step returned no saved audio path.")
    # Never serialize tensors, latent caches, or temporary input paths.
    actual = {key: value for key, value in audio.get("params", {}).items()
              if isinstance(value, (str, int, float, bool, type(None))) and key not in ("src_audio", "reference_audio")}
    return {"path": str(Path(audio["path"]).resolve()), "sample_rate": audio.get("sample_rate"),
            "parameters": actual, "backend": {"device": str(handler.device),
            "mlx_dit": handler.use_mlx_dit, "mlx_vae": handler.use_mlx_vae, "mlx_vae_chunk_size": 192}}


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
