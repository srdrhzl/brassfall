"""Install the two licensed Vefects masks from the user's Free Blood VFX Godot ZIP."""
from pathlib import Path
from zipfile import ZipFile
import sys

def install(archive, project):
    target = project / "game/art/vefects_blood"
    target.mkdir(parents=True, exist_ok=True)
    base = "Vefects/Free Blood VFX/"
    with ZipFile(archive) as package:
        for original, local in [("VFX/Textures/T_VFX_Splat_Directional_01.TGA", "directional.tga"), ("VFX/Textures/T_VFX_Splat_Radial_02.TGA", "radial.tga"), ("LICENSE.txt", "LICENSE.txt")]:
            (target / local).write_bytes(package.read(base + original))

if __name__ == "__main__":
    install(Path(sys.argv[1]), Path(sys.argv[2]) if len(sys.argv)>2 else Path(__file__).resolve().parents[1])
