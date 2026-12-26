"""SpinStore's changes to BariStore, applied once to the vendored copy. Kept so
they can be reviewed and re-applied to a newer upstream commit."""
import pathlib
import re

root = pathlib.Path(__file__).parent / "baristore"


def change(name, old, new):
    path = root / name
    text = path.read_text(encoding="utf-8")
    assert text.count(old) == 1, (name, old)
    path.write_text(text.replace(old, new), encoding="utf-8")


# Never replace itself from the upstream author's branch.
change("update.py", '    """The version the branch holds now."""\n',
       '    """SpinStore builds are updated only by running the install line again."""\n    return VERSION\n')
change("__init__.py", 'REPOSITORY = "barismd/BariStore"', 'REPOSITORY = "TheSuper123/SpinStore"')

# One preloaded source: SpinStore's releases.
path = root / "store.py"
text = path.read_text(encoding="utf-8")
text, n = re.subn(r'^OWN = .*$', 'OWN = "https://github.com/%s/releases/latest/download/apps.json" % REPOSITORY',
                  text, flags=re.M)
assert n == 1
text, n = re.subn(r'^DEFAULT_SOURCES = \[.*?^\]$', 'DEFAULT_SOURCES = [\n    (OWN, "SpinStore"),\n]', text,
                  flags=re.M | re.S)
assert n == 1
path.write_text(text, encoding="utf-8")

# No remotely controlled anisette server list: only the built-in servers.
change("apple/anisette.py", '    """Coalesce foreground, login and retry checks. Keep the last valid list on errors."""\n',
       '    """SpinStore uses the built-in SERVERS only; no list is downloaded."""\n    return\n')

# No module catalogue or supporter list from the upstream author.
change("modules.py", '"https://raw.githubusercontent.com/barismd/BariStore-Modules/main/catalog.json"',
       '"https://modules.disabled.invalid/catalog.json"')
change("modules.py", '"https://raw.githubusercontent.com/barismd/BariStore/lists/supporters.json"',
       '"https://modules.disabled.invalid/supporters.json"')

# Pairing: hold silent audio from the start. On an iPhone 17 Pro Max (a-Shell mini 2.5.1) iOS suspended
# a-Shell within seconds of leaving it, before the fallback that waits for a first suspension.
change("pairing/flow.py", "    try:\n        started = time.monotonic()\n",
       "    try:\n        if not held:\n            held.append(awake.hold())\n        started = time.monotonic()\n")
