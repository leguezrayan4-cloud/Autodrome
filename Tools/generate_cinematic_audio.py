#!/usr/bin/env python3
"""Generate original, sample-free cinematic audio beds for AUTODROME."""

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


def smoothstep(time, start, end):
    if time <= start:
        return 0.0
    if time >= end:
        return 1.0
    amount = (time - start) / (end - start)
    return amount * amount * (3.0 - 2.0 * amount)


def edge_fade(time, fade_in=0.08, fade_out=0.28):
    return smoothstep(time, 0.0, fade_in) * smoothstep(DURATION - time, 0.0, fade_out)


def sample_rpm(time, points):
    if time <= points[0][0]:
        return points[0][1]
    for (start, start_value), (end, end_value) in zip(points, points[1:]):
        if time <= end:
            amount = (time - start) / (end - start)
            amount = amount * amount * (3.0 - 2.0 * amount)
            return start_value + (end_value - start_value) * amount
    return points[-1][1]


def write_wave(name, channels, sample_at):
    path = OUTPUT_DIRECTORY / name
    with wave.open(str(path), "wb") as output:
        output.setnchannels(channels)
        output.setsampwidth(2)
        output.setframerate(RATE)
        frames = array("h")
        peak = 0.0

        for index in range(FRAME_COUNT):
            samples = sample_at(index / RATE)
            if channels == 1:
                samples = (samples,)

            for sample in samples:
                peak = max(peak, abs(sample))
                # Soft ceiling keeps the iPhone mix below digital saturation.
                sample = math.tanh(sample * 1.15) / math.tanh(1.15)
                frames.append(max(-32767, min(32767, round(sample * 32767))))

            if len(frames) >= 8192:
                if sys.byteorder != "little":
                    frames.byteswap()
                output.writeframes(frames.tobytes())
                frames = array("h")

        if frames:
            if sys.byteorder != "little":
                frames.byteswap()
            output.writeframes(frames.tobytes())

        print(f"{name}: peak={peak:.3f}")


def scaled_rpm(points):
    return tuple((time * TIME_SCALE, rpm) for time, rpm in points)


ENGINE_PROFILES = {
    "corvette_v8_engine.wav": {
        "cylinders": 8,
        "seed": 81,
        "character": "deep_v8",
        "starter": 0.20,
        "rpm": scaled_rpm((
            (0.0, 0), (0.55, 0), (0.82, 820), (1.42, 820),
            (1.92, 2500), (2.18, 6100), (2.28, 4300),
            (2.72, 6200), (3.22, 900), (5.82, 900),
            (6.16, 2800), (6.45, 3900), (6.83, 950),
            (8.55, 820), (9.1, 0),
        )),
        "pops": (2.28, 2.82, 6.84),
    },
    "lexus_lfa_v10_engine.wav": {
        "cylinders": 10,
        "seed": 1001,
        "character": "high_v10",
        "starter": 2.32,
        "rpm": scaled_rpm((
            (0.0, 0), (2.32, 0), (2.62, 180), (2.92, 900),
            (3.34, 900), (3.95, 7600), (4.12, 8900),
            (4.22, 6800), (4.75, 9700), (4.94, 9100),
            (5.42, 900), (8.55, 850), (9.1, 0),
        )),
        "pops": (4.23, 4.98, 5.46),
    },
    "mclaren_solus_v10_engine.wav": {
        "cylinders": 10,
        "seed": 520,
        "character": "race_v10",
        "starter": 4.56,
        "rpm": scaled_rpm((
            (0.0, 0), (4.56, 0), (4.83, 180), (5.12, 980),
            (5.34, 1500), (5.92, 8200), (6.1, 10100),
            (6.2, 7600), (6.53, 10200), (6.75, 8700),
            (7.25, 950), (8.55, 850), (9.1, 0),
        )),
        "pops": (6.20, 6.78, 7.28),
    },
}


def engine_track(profile):
    rng = random.Random(profile["seed"])
    points = profile["rpm"]
    cylinders = profile["cylinders"]
    character = profile["character"]
    start = profile["starter"] * TIME_SCALE
    pops = tuple(time * TIME_SCALE for time in profile["pops"])
    max_rpm = max(rpm for _, rpm in points)

    firing_phase = 0.0
    crank_phase = 0.0
    turbulence = 0.0
    induction = 0.0
    exhaust_noise = 0.0

    for time in (0.0,):
        pass

    def sample_at(time):
        nonlocal firing_phase, crank_phase, turbulence, induction, exhaust_noise
        rpm = sample_rpm(time, points)

        if rpm < 1.0:
            starter_progress = (time - start) / 0.48
            if 0.0 <= starter_progress <= 1.0:
                envelope = math.sin(math.pi * starter_progress) ** 1.15
                starter_tone = (
                    0.10 * math.sin(2 * math.pi * (29 + 17 * starter_progress) * time)
                    + 0.055 * math.sin(2 * math.pi * (71 + 9 * starter_progress) * time)
                    + 0.025 * rng.uniform(-1.0, 1.0)
                )
                return starter_tone * envelope * edge_fade(time)
            return 0.0

        load = min(rpm / max_rpm, 1.0)
        firing_frequency = rpm * cylinders / 120.0
        crank_frequency = rpm / 60.0
        firing_phase = (firing_phase + 2.0 * math.pi * firing_frequency / RATE) % (
            2.0 * math.pi
        )
        crank_phase = (crank_phase + 2.0 * math.pi * crank_frequency / RATE) % (
            2.0 * math.pi
        )

        if character == "deep_v8":
            balance = (0.50, 0.28, 0.14)
            rumble = 1.18
            high_whine = 0.030
        elif character == "high_v10":
            balance = (0.38, 0.23, 0.23)
            rumble = 0.72
            high_whine = 0.095
        else:
            balance = (0.32, 0.21, 0.30)
            rumble = 0.56
            high_whine = 0.145

        combustion = 0.0
        for harmonic in range(1, 18):
            frequency = firing_frequency * harmonic
            if frequency > 17_000:
                break
            if harmonic == 1:
                strength = balance[0]
            elif harmonic <= 4:
                strength = balance[1] / (harmonic ** 0.45)
            else:
                strength = balance[2] / (harmonic ** 1.18)
            combustion += strength * math.sin(
                firing_phase * harmonic
                + 0.09 * harmonic
                + (character == "race_v10") * 0.025 * harmonic
            )

        crank = (
            0.48 * math.sin(crank_phase)
            + 0.21 * math.sin(2.0 * crank_phase + 0.35)
            + 0.11 * math.sin(3.0 * crank_phase + 0.7)
        )

        turbulence += 0.018 * (rng.uniform(-1.0, 1.0) - turbulence)
        induction += 0.032 * (rng.uniform(-1.0, 1.0) - induction)
        exhaust_noise += 0.025 * (rng.uniform(-1.0, 1.0) - exhaust_noise)

        intake_tonal = math.sin(
            2.0 * math.pi * (290.0 + rpm * 0.23) * time
        )
        race_whine = math.sin(
            2.0 * math.pi * (540.0 + rpm * 0.31) * time
        )
        induction_layer = (
            0.18 * induction * (0.35 + 0.65 * load)
            + 0.11 * intake_tonal * high_whine
            + 0.08 * race_whine * high_whine
        )
        exhaust_layer = (
            0.16 * exhaust_noise * (0.45 + 0.55 * load)
            + 0.11 * math.sin(firing_phase * 0.5)
        )

        for pop_time in pops:
            elapsed = time - pop_time
            if 0.0 <= elapsed < 0.095:
                decay = math.exp(-elapsed * 43.0)
                crack = (
                    0.13 * math.sin(2.0 * math.pi * (175.0 - 850.0 * elapsed) * elapsed)
                    + 0.035 * rng.uniform(-1.0, 1.0)
                )
                exhaust_layer += crack * decay

        start_transient = time - start - 0.48
        transient = 0.0
        if 0.0 <= start_transient < 0.34:
            transient = (
                0.16 * math.sin(2.0 * math.pi * 58.0 * start_transient)
                * math.exp(-start_transient * 25.0)
            )

        rpm_gain = 0.58 + 0.42 * load
        if character == "deep_v8":
            signal = (
                rumble * crank * 0.44
                + combustion * 0.30
                + induction_layer * 0.72
                + exhaust_layer * 0.98
            )
        elif character == "high_v10":
            signal = (
                rumble * crank * 0.26
                + combustion * 0.34
                + induction_layer * 1.02
                + exhaust_layer * 0.82
            )
        else:
            signal = (
                rumble * crank * 0.22
                + combustion * 0.37
                + induction_layer * 1.15
                + exhaust_layer * 0.92
            )

        # Short shift dips prevent the profile from sounding like a continuous saw.
        shift_dips = (
            (2.28, 0.20),
            (4.22, 0.18),
            (4.94, 0.16),
            (6.20, 0.18),
            (6.78, 0.16),
        )
        for shift_time, width in shift_dips:
            scaled_shift = shift_time * TIME_SCALE
            if abs(time - scaled_shift) < width:
                amount = 1.0 - abs(time - scaled_shift) / width
                rpm_gain *= 1.0 - 0.28 * amount * amount

        signal = (signal * rpm_gain + transient) * edge_fade(time)
        return signal

    return sample_at


def mechanical_track():
    rng = random.Random(431)
    cues = (
        (0.27, 820, 0.085),
        (2.20, 1150, 0.060),
        (2.42, 880, 0.075),
        (2.83, 460, 0.055),
        (4.18, 1280, 0.070),
        (4.66, 950, 0.080),
        (4.99, 520, 0.060),
        (5.70, 760, 0.055),
        (5.84, 760, 0.055),
        (5.98, 760, 0.055),
        (6.18, 1300, 0.050),
        (6.32, 1300, 0.050),
        (6.46, 1300, 0.050),
    )

    def sample_at(time):
        output = 0.0
        for original_start, frequency, level in cues:
            start = original_start * TIME_SCALE
            elapsed = time - start
            if 0.0 <= elapsed < 0.145:
                click = math.sin(2.0 * math.pi * frequency * elapsed)
                body = math.sin(2.0 * math.pi * frequency * 0.19 * elapsed)
                metallic = math.sin(2.0 * math.pi * frequency * 2.7 * elapsed)
                envelope = math.exp(-elapsed * 31.0)
                output += level * (0.58 * click + 0.24 * body + 0.18 * metallic) * envelope

        fine_noise = rng.uniform(-1.0, 1.0) * 0.0012
        return (output + fine_noise) * edge_fade(time)

    return sample_at


def ambience_track():
    rng = random.Random(1601)
    left_noise = 0.0
    right_noise = 0.0

    def sample_at(time):
        nonlocal left_noise, right_noise
        left_noise += 0.0035 * (rng.uniform(-1.0, 1.0) - left_noise)
        right_noise += 0.0035 * (rng.uniform(-1.0, 1.0) - right_noise)
        envelope = edge_fade(time, fade_in=0.75, fade_out=1.15)

        air = (
            0.010 * left_noise * math.sin(2.0 * math.pi * 37.0 * time + 0.2)
            + 0.006 * math.sin(2.0 * math.pi * 58.0 * time)
            + 0.004 * math.sin(2.0 * math.pi * 121.0 * time + 0.6)
        )
        right = (
            0.010 * right_noise * math.sin(2.0 * math.pi * 41.0 * time)
            + 0.006 * math.sin(2.0 * math.pi * 58.0 * time + 0.18)
            + 0.004 * math.sin(2.0 * math.pi * 119.0 * time + 0.3)
        )
        return air * envelope, right * envelope

    return sample_at


def whoosh_track():
    rng = random.Random(2718)
    noise = 0.0
    events = (
        (1.62, -1),
        (3.48, 1),
        (5.35, -1),
        (6.38, 1),
    )

    def sample_at(time):
        nonlocal noise
        noise += 0.065 * (rng.uniform(-1.0, 1.0) - noise)
        left = 0.0
        right = 0.0

        for original_start, direction in events:
            start = original_start * TIME_SCALE
            amount = (time - start) / 0.64
            if 0.0 <= amount <= 1.0:
                envelope = math.sin(math.pi * amount) ** 1.35
                pan = direction * (1.0 - 2.0 * amount)
                sweep = math.sin(
                    2.0 * math.pi * (95.0 + 520.0 * amount) * (time - start)
                )
                air = noise * 0.72 + sweep * 0.28
                layer = air * envelope * 0.095
                left += layer * math.sqrt(max(0.0, (1.0 - pan) / 2.0))
                right += layer * math.sqrt(max(0.0, (1.0 + pan) / 2.0))

        return left * edge_fade(time), right * edge_fade(time)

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
