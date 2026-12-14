"""Prepare local stereo WAVs from a compatible audio clip. Requires FFmpeg.

Run from the project root: python tools/sfx/build_m4a1.py INPUT_FILE
The recording and rendered samples are private and must stay out of Git.
"""
import argparse
import array
import math
from pathlib import Path
import subprocess
import sys
import wave

RATE = 44100
OUTPUT = Path(__file__).resolve().parents[2] / "game" / "sfx"


def frames(ms):
    return round(ms * RATE / 1000)


def fade(x):
    return 0.5 - 0.5 * math.cos(math.pi * max(0, min(1, x)))


def render(samples, name, start, tail_start, end, target_db):
    count = frames(end - tail_start)
    attack = frames(start)
    tail = frames(tail_start)
    audio = []
    for i in range(count):
        # End the crossfade before the next transient in the recorded run.
        mix = fade((i - frames(49)) / frames(16)) if start != tail_start else 1.0
        env = fade(i / frames(1.6)) * fade((count - 1 - i) / frames(85))
        for c in (0, 1):
            value = samples[(tail + i)*2 + c] * mix
            if mix < 1.0:
                value += samples[(attack + i)*2 + c] * (1 - mix)
            audio.append(value * env)
    # Match the first 50 ms to the other local player effects, retaining peak headroom.
    window = audio[:frames(50)*2]
    rms = math.sqrt(sum(x*x for x in window) / len(window))
    peak = max(map(abs, audio))
    gain = min(10**(target_db/20) / rms, 0.63 / peak)
    pcm = array.array("h", (round(x * gain * 32767) for x in audio))
    if sys.byteorder != "little":
        pcm.byteswap()
    with wave.open(str(OUTPUT / name), "wb") as dst:
        dst.setparams((2, 2, RATE, count, "NONE", "not compressed"))
        dst.writeframes(pcm.tobytes())
    print(f"{name}: {count} frames, peak {20*math.log10(peak*gain):.2f} dBFS, gain {20*math.log10(gain):.2f} dB")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    source = parser.parse_args().source
    # MP3 decoding overshoots 0 dBFS. Keep float precision until after attenuation.
    raw = subprocess.check_output(["ffmpeg", "-nostdin", "-v", "error", "-i", str(source),
                                   "-vn", "-ar", str(RATE), "-ac", "2", "-f", "f32le", "-"])
    samples = array.array("f", raw)
    if sys.byteorder != "little":
        samples.byteswap()
    if len(samples) < 2 * frames(3479):
        parser.error("Input too short for the selected cut points.")
    render(samples, "m4a1_tap.wav", 3025, 3025, 3479, -12.5)
    # Four distinct attacks and three clean decays from the same recording.
    for index, (start, tail, end) in enumerate([(1788, 2355, 2779), (1869, 1131, 1540),
                                                 (1950, 3025, 3479), (2031, 2355, 2779)], 1):
        render(samples, f"m4a1_burst_{index}.wav", start, tail, end, -13.2)


if __name__ == "__main__":
    main()
