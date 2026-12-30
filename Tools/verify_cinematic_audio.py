#!/usr/bin/env python3
"""Validate the generated AUTODROME cinematic audio bundles."""

from array import array
from pathlib import Path
import sys
import wave


EXPECTED = {
    "corvette_v8_engine.wav": (1, 7.45, 7.55),
    "lexus_lfa_v10_engine.wav": (1, 7.45, 7.55),
    "mclaren_solus_v10_engine.wav": (1, 7.45, 7.55),
    "mechanical_cues.wav": (1, 7.45, 7.55),
    "camera_orbit_whooshes.wav": (2, 7.45, 7.55),
    "showroom_ambience.wav": (2, 7.45, 7.55),
}

AUDIO_DIRECTORY = Path(__file__).resolve().parents[1] / "Resources" / "Audio"


def read_samples(path):
    with wave.open(str(path), "rb") as source:
        channels = source.getnchannels()
        sample_width = source.getsampwidth()
        sample_rate = source.getframerate()
        frame_count = source.getnframes()
        raw = source.readframes(frame_count)

    if sample_width != 2:
        raise RuntimeError(f"{path.name}: expected 16-bit PCM")

    samples = array("h")
    samples.frombytes(raw)
    if sys.byteorder != "little":
        samples.byteswap()

    return channels, sample_rate, frame_count, samples


def peak(samples):
    return max(abs(value) / 32768.0 for value in samples)


def edge_peak(samples, channels, frame_count):
    edge_frames = max(1, min(RATE_EDGE_FRAMES, frame_count // 20))
    start = list(samples[: edge_frames * channels])
    end = list(samples[-edge_frames * channels:])
    return max(
        abs(value) / 32768.0
        for value in start + end
    )


RATE_EDGE_FRAMES = 240


def main():
    failures = []
    for name, (expected_channels, minimum_duration, maximum_duration) in EXPECTED.items():
        path = AUDIO_DIRECTORY / name
        if not path.is_file() or path.stat().st_size == 0:
            failures.append(f"{name}: absent or empty")
            continue

        try:
            channels, sample_rate, frame_count, samples = read_samples(path)
            duration = frame_count / sample_rate
        except Exception as error:
            failures.append(f"{name}: {error}")
            continue

        if channels != expected_channels:
            failures.append(
                f"{name}: expected {expected_channels} channel(s), got {channels}"
            )
        if sample_rate != 48_000:
            failures.append(f"{name}: expected 48000 Hz, got {sample_rate} Hz")
        if not minimum_duration <= duration <= maximum_duration:
            failures.append(f"{name}: unexpected duration {duration:.3f}s")
        if peak(samples) > 0.92:
            failures.append(f"{name}: peak too close to clipping")
        if edge_peak(samples, channels, frame_count) > 0.025:
            failures.append(f"{name}: edge is not faded safely")

    if failures:
        for failure in failures:
            print(f"ERROR: {failure}", file=sys.stderr)
        return 1

    print("Cinematic audio validation passed: 6 WAV resources, 48 kHz, 16-bit PCM.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
