"""Cut the owner's heavy-MG and Micro Uzi recordings into game takes.

For each gun two Ogg files (the Uzi gets a right-hand and a left-hand pair, _r and _l):
  <stem>_auto.ogg  held fire: from the gap before the take's 2nd round to a loop end;
                   the loop end is crossfaded into the loop start so Godot's sample-accurate
                   Ogg loop (loop_offset) runs seamlessly.
  <stem>_last.ogg  the take's last round with its echo: a lone pull, and the end of a burst.
The Uzi recording is close-miked and dry (silent 0.1 s after the last round), so it is mixed
first: low cut, a little body, the harsh presence and the top end taken down, gentle
compression, and an outdoor reverb (generated impulse response: early reflections plus a
decaying noise tail) whose tail carries the end of a burst.
Prints the loop offset, the cut points and levels.
Usage: python -I build_takes.py <src_dir> <out_dir> <ak_auto.mp3> [hmg] [uzi]
"""
import array, math, os, random, subprocess, sys

SR = 44100
src_dir, out_dir, ak_path = sys.argv[1:4]
only = sys.argv[4:]


def make_ir(path, seconds, rt60, seed):
    """Stereo outdoor-ish impulse response: a few early reflections, then a diffuse tail."""
    rng = random.Random(seed)
    n = int(seconds * SR)
    chans = []
    for side in range(2):
        ir = [0.0] * n
        for ms, gain in [(9, 0.5), (17, 0.38), (26, 0.3), (38, 0.24), (55, 0.17), (74, 0.12)]:
            k = int((ms + rng.uniform(-2.5, 2.5)) * SR / 1000)
            ir[k] += gain * (1 if rng.random() < 0.5 else -1)
        start = int(0.02 * SR)
        smooth = 0.0
        for k in range(start, n):
            t = (k - start) / SR
            # Air soaks up the top end as the tail goes on: a one-pole low-pass that closes.
            a = min(0.92, 0.35 + t * 1.2)
            smooth = smooth * a + rng.gauss(0.0, 1.0) * (1 - a)
            ir[k] += smooth * 0.35 * 10 ** (-3.0 * t / rt60) * min(1.0, (k - start) / (0.03 * SR))
        chans.append(ir)
    pcm = array.array("h")
    peak = max(max(abs(v) for v in c) for c in chans)
    for l, r in zip(*chans):
        pcm.append(int(l / peak * 32000))
        pcm.append(int(r / peak * 32000))
    raw = path + ".raw"
    with open(raw, "wb") as f:
        f.write(pcm.tobytes())
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", raw, path], check=True)
    os.remove(raw)


def decode(path, filters=None, reverb=None):
    cmd = ["ffmpeg", "-v", "error", "-i", path]
    if reverb:
        ir, wet = reverb
        cmd += ["-i", ir, "-filter_complex",
                "[0:a]aformat=sample_rates=%d:channel_layouts=stereo,%sapad=pad_dur=2,asplit[d][w];" % (SR, (filters + ",") if filters else "") +
                "[w][1:a]afir=irnorm=-1,highpass=f=250,lowpass=f=7000[r];" +
                "[d][r]amix=inputs=2:weights='1 %.3f':normalize=0" % wet]
    elif filters:
        cmd += ["-af", filters]
    cmd += ["-ac", "2", "-ar", str(SR), "-f", "s16le", "-"]
    raw = subprocess.run(cmd, capture_output=True, check=True).stdout
    data = array.array("h", raw)
    return [float(v) / 32768.0 for v in data[0::2]], [float(v) / 32768.0 for v in data[1::2]]


def mono_env(ch, ms=2.0):
    h = int(SR * ms / 1000)
    left, right = ch
    out = []
    for i in range(0, len(left) - h, h):
        s = 0.0
        for k in range(i, i + h):
            m = (left[k] + right[k]) * 0.5
            s += m * m
        out.append(math.sqrt(s / h))
    return out, h


def quietest(env, h, t0, t1):
    a, b = int(t0 * SR / h), int(t1 * SR / h)
    k = min(range(a, b), key=lambda j: env[j - 1] + env[j] + env[j + 1])
    return k * h / SR + h / SR / 2


def rms(ch, t0, t1):
    a, b = int(t0 * SR), int(t1 * SR)
    s = sum(((ch[0][k] + ch[1][k]) * 0.5) ** 2 for k in range(a, b))
    return math.sqrt(s / (b - a))


def write(path, ch, t0, t1, gain, fade_in=0.003, fade_out=0.0, loop=None, pan=0.0):
    a, b = int(t0 * SR), int(t1 * SR)
    left, right = ch[0][a:b], ch[1][a:b]
    if loop:
        # loop = (loop_start, xfade): blend the run-up to the loop start into the file's end.
        ls, xf = loop
        n = int(xf * SR)
        s0 = int(ls * SR) - n
        for i in range(n):
            w = (i + 0.5) / n
            fo, fi = math.cos(w * math.pi / 2), math.sin(w * math.pi / 2)
            j = len(left) - n + i
            left[j] = left[j] * fo + ch[0][s0 + i] * fi
            right[j] = right[j] * fo + ch[1][s0 + i] * fi
    if pan:
        # Constant-power pan of the middle; the side (stereo width) is kept.
        angle = (pan + 1.0) * math.pi / 4
        gl, gr = math.cos(angle) * math.sqrt(2), math.sin(angle) * math.sqrt(2)
        for i in range(len(left)):
            mid, side = (left[i] + right[i]) * 0.5, (left[i] - right[i]) * 0.5
            left[i], right[i] = mid * gl + side, mid * gr - side
    nin = int(fade_in * SR)
    for i in range(nin):
        w = i / nin
        left[i] *= w
        right[i] *= w
    nout = int(fade_out * SR)
    for i in range(nout):
        w = (1.0 - i / nout) ** 2
        left[len(left) - nout + i] *= w
        right[len(right) - nout + i] *= w
    peak = max(max(abs(v) for v in left), max(abs(v) for v in right)) * gain
    if peak > 0.97:
        gain *= 0.97 / peak
    pcm = array.array("h")
    for l, r in zip(left, right):
        pcm.append(max(-32767, min(32767, int(l * gain * 32767))))
        pcm.append(max(-32767, min(32767, int(r * gain * 32767))))
    raw = path[:-4] + ".raw"
    with open(raw, "wb") as f:
        f.write(pcm.tobytes())
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", raw,
                    "-c:a", "libvorbis", "-q:a", "6", path], check=True)
    os.remove(raw)
    return gain, peak


ak = decode(ak_path)
ak_level = rms(ak, 0.23, 0.795)
print("AK loop rms %.4f" % ak_level)

GUNS = {
    "hmg": dict(src="Machine gun sound effects.mp3",
                filters="bandreject=f=11900:width_type=h:w=1400,bandreject=f=11900:width_type=h:w=1400,lowpass=f=11000",
                first=(1.93, 2.03), ls=(2.80, 2.95), le=(10.40, 10.52), last=(10.59, 10.635), tail_end=11.95,
                db=1.5, pans={"": 0.0}),
    "uzi": dict(src="Micro Uzi Sound Effects.mp3",
                filters="highpass=f=70,equalizer=f=160:t=q:w=0.9:g=3.5,equalizer=f=3400:t=q:w=1.2:g=-3,"
                        "highshelf=f=9000:g=-3,acompressor=threshold=0.12:ratio=2.5:attack=3:release=80:makeup=1.6",
                reverb=(0.95, 1.25, 17, 0.06),
                first=(16.46, 16.49), ls=(16.51, 16.54), le=(19.80, 19.83), last=(20.225, 20.245), tail_end=21.02,
                db=-1.0, pans={"_r": 0.28, "_l": -0.28}),
}
for stem, g in GUNS.items():
    if only and stem not in only:
        continue
    reverb = None
    if "reverb" in g:
        seconds, rt60, seed, wet = g["reverb"]
        ir = os.path.join(out_dir, stem + "_ir.wav")
        make_ir(ir, seconds, rt60, seed)
        reverb = (ir, wet)
    ch = decode(os.path.join(src_dir, g["src"]), g["filters"], reverb)
    env, h = mono_env(ch)
    start = quietest(env, h, *g["first"])
    ls = quietest(env, h, *g["ls"])
    le = quietest(env, h, *g["le"])
    last = quietest(env, h, *g["last"])
    level = rms(ch, ls, le)
    gain = ak_level / level * 10 ** (g["db"] / 20)
    for suffix, pan in g["pans"].items():
        g1, p1 = write(os.path.join(out_dir, stem + "_auto" + suffix + ".ogg"), ch, start, le, gain, loop=(ls, 0.012), pan=pan)
        g2, _ = write(os.path.join(out_dir, stem + "_last" + suffix + ".ogg"), ch, last, g["tail_end"], g1,
                      fade_out=(g["tail_end"] - last) * 0.5, pan=pan)
        print("%s%s gain %.2f (peak %.2f)" % (stem, suffix, g1, p1))
    print("%s start %.4f loop_start %.4f loop_end %.4f last %.4f" % (stem, start, ls, le, last))
    print("%s LOOP_OFFSET %.4f LENGTH %.4f (loop rms %.4f)" % (stem, ls - start, le - start, level))
    # How the end of a burst dies away: level every 50 ms after the last round.
    print("%s tail" % stem, " ".join("%.3f" % rms(ch, last + k * 0.05, last + (k + 1) * 0.05) for k in range(int((g["tail_end"] - last) / 0.05))))
