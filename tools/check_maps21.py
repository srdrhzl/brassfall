"""Run a private Windows release with an isolated profile and an external test scene."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("release", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("mode", choices=["start", "wide", "hud", "all", "grove", "frost"])
    args = parser.parse_args()
    mode = args.mode
    src = args.release.resolve(strict=True)
    if src.suffix.lower() != ".exe":
        parser.error("supply the local Brassfall Windows executable")
    output = args.output.resolve() / mode
    output.mkdir(parents=True, exist_ok=True)
    scene_script = Path(__file__).resolve().parents[1] / "tests/tur19/maps21.gd"
    with tempfile.TemporaryDirectory(dir=output) as tmp:
        stage = Path(tmp)
        profile = stage / "profile"
        data = profile / "Godot/app_userdata/Brassfall"
        data.mkdir(parents=True)
        exe = stage / src.name
        shutil.copyfile(src, exe)
        if hashlib.sha256(exe.read_bytes()).digest() != hashlib.sha256(src.read_bytes()).digest():
            raise RuntimeError("executable copy mismatch")
        if mode != "start":
            script = scene_script.read_text(encoding="utf8")
            scene = data / "qa.tscn"
            scene.write_text('[gd_scene load_steps=2 format=3]\n\n'
                             '[sub_resource type="GDScript" id="GDScript_test"]\n'
                             'script/source = ' + json.dumps(script) + '\n\n'
                             '[node name="ReleaseTest" type="Node"]\n'
                             'script = SubResource("GDScript_test")\n', encoding="utf8")
            (stage / "override.cfg").write_text('[application]\nrun/main_scene="' +
                                                scene.as_posix() + '"\n', encoding="utf8")
        log_path = stage / "run.log"
        resolution = {"wide": "1798x707", "grove": "1798x707", "frost": "1798x695",
                      "hud": "1600x900"}.get(mode, "1280x720")
        cmd = [exe, "--windowed", "--position", "-12000,-12000", "--resolution", resolution,
               "--audio-driver", "Dummy", "--log-file", log_path, "--fixed-fps", "60",
               "--quit-after", "32" if mode == "start" else "1800"]
        result = subprocess.run(cmd, env=dict(os.environ, APPDATA=str(profile),
                                OUT21=str(stage), MODE21=mode), cwd=stage, timeout=240,
                                creationflags=subprocess.CREATE_NO_WINDOW, capture_output=True)
        log = log_path.read_text(encoding="utf8", errors="replace")
        shutil.copyfile(log_path, output / "run.log")
        captures = sorted(stage.glob("*.png"))
        expected = {"start": 0, "wide": 2, "hud": 1, "all": 2, "grove": 1, "frost": 1}[mode]
        if mode in {"all", "wide"} and {p.stem for p in captures} != {"grove", "frost"}:
            raise RuntimeError(f"Unexpected map set: {[p.stem for p in captures]}")
        if mode in {"grove", "frost"} and (not (stage / (mode + ".png")).is_file() or
                                           "FRAMING " + mode not in log):
            raise RuntimeError(f"Missing {mode} frame or framing check")
        if (result.returncode or "ERROR:" in log or "FAIL21" in log or
                (mode != "start" and "OK21" not in log) or len(captures) != expected):
            raise RuntimeError(f"Windows {mode} check failed, inspect {output / 'run.log'}")
        for capture in captures:
            shutil.copyfile(capture, output / capture.name)
        print(f"Windows {mode} passed with {len(captures)} captures")


if __name__ == "__main__":
    main()
