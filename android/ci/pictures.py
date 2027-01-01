"""Prints small copies of the pictures, so people who can read the log, but not download artifacts, see the screens."""
import base64, io, pathlib
from PIL import Image

for path in sorted(pathlib.Path("shots").glob("*.png")):
    picture = Image.open(path).convert("RGB")
    picture.thumbnail((1000, 1000))
    small = io.BytesIO()
    picture.save(small, "JPEG", quality=60)
    data = base64.b64encode(small.getvalue()).decode()
    for i in range(0, len(data), 4000): print(f"PIC {path.stem} {data[i:i + 4000]}")
