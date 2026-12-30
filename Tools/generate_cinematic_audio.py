#!/usr/bin/env python3
"""Generate original, sample-free sound beds for the AUTODROME intro."""

from array import array
import math
from pathlib import Path
import random
import sys
import wave


RATE = 48_000
DURATION = 7.5
REFERENCE_DURATION = 9.1
TIME_SCALE = DURATION / REFERENCE_DURATION
FRAME_COUNT = round(RATE * DURATION)
OUTPUT_DIRECTORY = Path(__file__).resolve().parents[1] / "Resources" / "Audio"


def eased_value(time, points):
    if time <= points[0][0]:
        return points[0][1]
    for (start, start_value), (end, end_value) in zip(points, points[1:]):
        if time <= end:
            amount = (time - start) / (end - start)
            amount = amount * amount * (3 - 2 * amount)
            return start_value + (end_value - start_value) * amount
    return points[-1][1]


def fade(time, start, end):
    if time <= start or time >= end:
        return 0.0
    amount = (time - start) / (end - start)
    return math.sin(math.pi * amount / 2) ** 2


def write_wave(name, channels, sample_at):
    path = OUTPUT_DIRECTORY / name
    with wave.open(str(path), "wb") as output:
        output.setnchannels(channels)
        output.setsampwidth(2)
        output.setframerate(RATE)
        frames = array("h")
        for index in range(FRAME_COUNT):
            samples = sample_at(index / RATE)
            if channels == 1:
                samples = (samples,)
            for sample in samples:
                clipped = max(-0.92, min(0.92, sample))
                frames.append(round(clipped * 32767))
            if len(frames) >= 8192:
                if frames.itemsize != 2:
                    raise RuntimeError("Unexpected signed sample width")
                if sys.byteorder != "little":
                    frames.byteswap()
                output.writeframes(frames.tobytes())
                frames = array("h")
        if frames:
            if sys.byteorder != "little":
                frames.byteswap()
            output.writeframes(frames.tobytes())


ENGINE_PROFILES = {
    "corvette_v8_engine.wav": {
        "cylinders": 8,
        "seed": 81,
        "partials": (1.0, 0.56, 0.34, 0.2, 0.12, 0.08, 0.05, 0.03),
        "whine": 0.045,
        "rpm": (
            (0.0, 0),
            (0.55, 0),
            (0.82, 820),
            (1.42, 820),
            (1.92, 2500),
            (2.18, 6100),
            (2.28, 4300),
            (2.72, 6200),
            (3.22, 900),
            (5.82, 900),
            (6.16, 2800),
            (6.45, 3900),
            (6.83, 950),
            (8.55, 820),
            (9.1, 0),
        ),
        "starter": 0.2,
        "pops": (2.28, 2.82, 6.84),
    },
    "lexus_lfa_v10_engine.wav": {
        "cylinders": 10,
        "seed": 1001,
        "partials": (1.0, 0.7, 0.48, 0.32, 0.22, 0.16, 0.12, 0.085, 0.06, 0.04),
        "whine": 0.11,
        "rpm": (
            (0.0, 0),
            (2.32, 0),
            (2.62, 180),
            (2.92, 900),
            (3.34, 900),
            (3.95, 7600),
            (4.12, 8900),
            (4.22, 6800),
            (4.75, 9700),
            (4.94, 9100),
            (5.42, 900),
            (8.55, 850),
            (9.1, 0),
        ),
        "starter": 2.32,
        "pops": (4.23, 4.98, 5.46),
    },
    "mclaren_solus_v10_engine.wav": {
        "cylinders": 10,
        "seed": 520,
        "partials": (1.0, 0.78, 0.55, 0.39, 0.28, 0.2, 0.14, 0.1, 0.075, 0.05),
        "whine": 0.15,
        "rpm": (
            (0.0, 0),
            (4.56, 0),
            (4.83, 180),
            (5.12, 980),
            (5.34, 1500),
            (5.92, 8200),
            (6.1, 10100),
            (6.2, 7600),
            (6.53, 10200),
            (6.75, 8700),
            (7.25, 950),
            (8.55, 850),
            (9.1, 0),
        ),
        "starter": 4.56,
        "pops": (6.2, 6.78, 7.28),
    },
}


def engine_track(profile):
    rng = random.Random(profile["seed"])
    partials = profile["partials"]
    rpm_points = tuple(
        (time * TIME_SCALE, rpm)
        for time, rpm in profile["rpm"]
    )
    max_rpm = max(value for _, value in rpm_points)
    start = profile["starter"] * TIME_SCALE
    pops = tuple(time * TIME_SCALE for time in profile["pops"])
    phase = 0.0
    crank_phase = 0.0
    filtered_noise = 0.0

    def sample_at(time):
        nonlocal phase, crank_phase, filtered_noise
        rpm = eased_value(time, rpm_points)
        if rpm < 1:
            starter_progress = (time - start) / 0.44
            if 0 <= starter_progress <= 1:
                starter_envelope = math.sin(math.pi * starter_progress) ** 1.4
                starter = (
                    0.12 * math.sin(2 * math.pi * 31 * time)
                    + 0.035 * rng.uniform(-1, 1)
                ) * starter_envelope
            else:
                starter = 0.0
            return starter

        firing_rate = rpm * profile["cylinders"] / 120
        phase = (phase + 2 * math.pi * firing_rate / RATE) % (2 * math.pi)
        crank_rate = rpm / 60
        crank_phase = (crank_phase + 2 * math.pi * crank_rate / RATE) % (2 * math.pi)

        exhaust = 0.0
        for harmonic, strength in enumerate(partials, start=1):
            harmonic_frequency = firing_rate * harmonic
            if harmonic_frequency > RATE * 0.46:
                break
            exhaust += strength * math.sin(phase * harmonic + 0.11 * harmonic)

        low_order = (
            0.5 * math.sin(2 * crank_phase)
            + 0.22 * math.sin(4 * crank_phase + 0.4)
        )
        noise_cutoff = 0.012 + 0.065 * min(rpm / max_rpm, 1)
        filtered_noise += noise_cutoff * (rng.uniform(-1, 1) - filtered_noise)
        intake = filtered_noise * (0.12 + 0.18 * rpm / max_rpm)
        whine_frequency = 320 + rpm * 0.19
        intake_whine = math.sin(2 * math.pi * whine_frequency * time) * profile["whine"]
        gain = 0.11 + 0.22 * min(rpm / max_rpm, 1)
        signal = (0.29 * exhaust + 0.16 * low_order + intake + intake_whine) * gain

        start_transient = time - start - 0.44
        if 0 <= start_transient < 0.24:
            signal += (
                0.16
                * math.sin(2 * math.pi * 67 * start_transient)
                * math.exp(-start_transient * 28)
            )
        for pop_time in pops:
            elapsed = time - pop_time
            if 0 <= elapsed < 0.075:
                signal += (
                    0.12 * math.sin(2 * math.pi * (115 - 240 * elapsed) * elapsed)
                    + 0.018 * rng.uniform(-1, 1)
                ) * math.exp(-elapsed * 44)

        fade_out = min(1.0, max(0.0, (DURATION - time) / 0.55))
        return signal * fade_out

    return sample_at


def mechanical_track():
    rng = random.Random(431)
    shift_cues = (
        (0.27, 820, 0.11),
        (2.2, 1150, 0.075),
        (2.83, 460, 0.065),
        (2.42, 880, 0.1),
        (4.18, 1280, 0.08),
        (4.99, 520, 0.07),
        (4.66, 950, 0.1),
    )
    headlight_cues = (
        (5.70, 760, 0.065),
        (5.84, 760, 0.065),
        (5.98, 760, 0.065),
        (6.18, 1300, 0.055),
        (6.32, 1300, 0.055),
        (6.46, 1300, 0.055),
    )
    cues = tuple(
        (start * TIME_SCALE, frequency, level)
        for start, frequency, level in shift_cues
    ) + headlight_cues

    def sample_at(time):
        output = 0.0
        for start, frequency, level in cues:
            elapsed = time - start
            if 0 <= elapsed < 0.13:
                click = math.sin(2 * math.pi * frequency * elapsed)
                body = math.sin(2 * math.pi * (frequency * 0.19) * elapsed)
                output += level * (0.72 * click + 0.28 * body) * math.exp(-elapsed * 34)
        noise = rng.uniform(-1, 1) * 0.002
        return (output + noise) * fade(time, 0, DURATION)

    return sample_at


def ambience_track():
    rng = random.Random(1601)
    left_noise = 0.0
    right_noise = 0.0

    def sample_at(time):
        nonlocal left_noise, right_noise
        left_noise += 0.004 * (rng.uniform(-1, 1) - left_noise)
        right_noise += 0.004 * (rng.uniform(-1, 1) - right_noise)
        envelope = fade(time, 0, 0.9) * min(
            1.0,
            max(0.0, (DURATION - time) / 1.0)
        )
        hum = 0.012 * math.sin(2 * math.pi * 58 * time)
        low_room = 0.008 * math.sin(2 * math.pi * 97 * time + 0.4)
        return (
            (hum + low_room + 0.018 * left_noise) * envelope,
            (hum + low_room + 0.018 * right_noise) * envelope,
        )

    return sample_at


def whoosh_track():
    rng = random.Random(2718)
    noise = 0.0
    events = tuple(
        (time * TIME_SCALE, direction)
        for time, direction in ((1.62, -1), (3.48, 1), (5.35, -1), (6.38, 1))
    )

    def sample_at(time):
        nonlocal noise
        noise += 0.08 * (rng.uniform(-1, 1) - noise)
        left = right = 0.0
        for start, direction in events:
            amount = (time - start) / 0.56
            if 0 <= amount <= 1:
                envelope = math.sin(math.pi * amount) ** 1.6
                pan = direction * (1 - 2 * amount) * 0.72
                sweep = math.sin(2 * math.pi * (115 + 430 * amount) * (time - start))
                layer = (0.55 * noise + 0.45 * sweep) * envelope * 0.11
                left += layer * math.sqrt((1 - pan) / 2)
                right += layer * math.sqrt((1 + pan) / 2)
        return left, right

    return sample_at


def main():
    OUTPUT_DIRECTORY.mkdir(parents=True, exist_ok=True)
    for filename, profile in ENGINE_PROFILES.items():
        write_wave(filename, 1, engine_track(profile))
    write_wave("showroom_ambience.wav", 2, ambience_track())
    write_wave("mechanical_cues.wav", 1, mechanical_track())
    write_wave("camera_orbit_whooshes.wav", 2, whoosh_track())


if __name__ == "__main__":
    main()
