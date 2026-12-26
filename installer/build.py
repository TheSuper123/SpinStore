#!/usr/bin/env python3
"""build.py <release tag> <out dir>: spinstall.tar.gz and spinstall.sh, the script pinned to that archive."""
import hashlib
import pathlib
import sys
import tarfile

here = pathlib.Path(__file__).parent
tag, out = sys.argv[1], pathlib.Path(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)
archive = out / "spinstall.tar.gz"
with tarfile.open(archive, "w:gz") as tar:
    for path in sorted((here / "baristore").rglob("*")) + [here / "LICENSE"]:
        if path.is_file() and "__pycache__" not in path.parts:
            name = path.relative_to(here).as_posix()
            tar.add(path, name if name.startswith("baristore/") else "baristore/" + name)
url = f"https://github.com/TheSuper123/SpinStore/releases/download/{tag}/{archive.name}"
script = (here / "install.sh.in").read_text()
script = script.replace("@SHA256@", hashlib.sha256(archive.read_bytes()).hexdigest()).replace("@URL@", url)
(out / "spinstall.sh").write_text(script)
