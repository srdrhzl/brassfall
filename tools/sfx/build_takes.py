"""Cut the user's heavy-MG and Micro Uzi recordings into game takes.

For each gun two Ogg files:
  <stem>_auto.ogg  held fire: from the gap before the take's 2nd round to a loop end;
                   the loop end is crossfaded into the loop start so Godot's sample-accurate
                   Ogg loop (loop_offset) runs seamlessly.
  <stem>_last.ogg  the take's last round with its echo: a lone pull, and the end of a burst.
Prints the loop offset, the gaps between rounds inside the auto file, and levels.
Usage: python -I build_takes.py <src_dir> <out_dir> <ak_auto.mp3>
"""
import array, math, os, subprocess, sys

SR = 44100
src_dir, out_dir, ak_path = sys.argv[1:4]


def decode(path, filters=None):
    cmd = ["ffmpeg", "-v", "error", "-i", path]
    if filters:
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


def gaps_between(env, h, t0, t1, period):
    """Quietest point in each period-long window, walking from t0."""
    found = []
    t = t0
    while t + period < t1:
        g = quietest(env, h, t + period * 0.6, t + period * 1.4)
        found.append(g)
        t = g
    return found


def write(path, ch, t0, t1, gain, fade_in=0.003, fade_out=0.0, loop=None):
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
    wav = path[:-4] + ".raw"
    with open(wav, "wb") as f:
        f.write(pcm.tobytes())
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", wav,
                    "-c:a", "libvorbis", "-q:a", "6", path], check=True)
    os.remove(wav)
    return gain, peak


ak = decode(ak_path)
ak_level = rms(ak, 0.23, 0.795)
print("AK loop rms %.4f" % ak_level)

GUNS = {
    # stem: source, filters, first-round gap window, loop start window, loop end window,
    #       last round start window, tail end, level vs the AK (dB)
    "hmg": ("Machine gun sound effects.mp3",
            "bandreject=f=11900:width_type=h:w=1400,bandreject=f=11900:width_type=h:w=1400,lowpass=f=11000",
            (1.93, 2.03), (2.80, 2.95), (10.40, 10.52), (10.59, 10.635), 11.95, 1.5, 0.108),
    "uzi": ("Micro Uzi Sound Effects.mp3", None,
            (16.46, 16.49), (16.51, 16.54), (19.80, 19.83), (20.225, 20.245), 20.62, -2.5, 0.039),
}
for stem, (name, filters, first, ls_win, le_win, last_win, tail_end, db, period) in GUNS.items():
    ch = decode(os.path.join(src_dir, name), filters)
    env, h = mono_env(ch)
    start = quietest(env, h, *first)
    ls = quietest(env, h, *ls_win)
    le = quietest(env, h, *le_win)
    last = quietest(env, h, *last_win)
    level = rms(ch, ls, le)
    gain = ak_level / level * 10 ** (db / 20)
    xf = 0.012
    g1, p1 = write(os.path.join(out_dir, stem + "_auto.ogg"), ch, start, le, gain, loop=(ls, xf))
    g2, p2 = write(os.path.join(out_dir, stem + "_last.ogg"), ch, last, tail_end, g1, fade_out=(tail_end - last) * 0.5)
    print("%s start %.4f loop_start %.4f loop_end %.4f last %.4f" % (stem, start, ls, le, last))
    print("%s LOOP_OFFSET %.4f LENGTH %.4f gain %.2f (peak %.2f) last gain %.2f" % (stem, ls - start, le - start, g1, p1, g2))
    print("%s env at start %.4f ls %.4f le %.4f last %.4f (loop rms %.4f)" % (stem, env[int(start * SR / h)], env[int(ls * SR / h)], env[int(le * SR / h)], env[int(last * SR / h)], level))
    print("%s rounds in loop %.1f" % (stem, (le - ls) / period))
