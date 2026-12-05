#!/usr/bin/env python3
"""Check that the app ships the offline recordings its audio engine requires."""
from pathlib import Path
import sys
import wave
import array
import hashlib
import json

root = Path(sys.argv[1]) / "Sounds"
manifest = json.loads((root / "Orchestra-Sources.json").read_text())
expected = {"clap"}
for animal in ["puppy", "kitten", "chicken", "pig", "cow", "frog"]:
    expected.update([animal, animal + "-short"])
    if animal not in ["puppy", "frog"]:
        expected.add(animal + "-long")
recordings = [item for item in manifest if "file" in item]
assert {item["identifier"] for item in recordings} == expected
credits = (root / "CREDITS.txt").read_text()
for item in recordings:
    path = root / item["file"]
    assert item["license"] == "CC0-1.0" and item["source_url"] in credits
    assert hashlib.sha256(path.read_bytes()).hexdigest() == item["sha256"]
    with wave.open(str(path)) as sound:
        assert (sound.getnchannels(), sound.getframerate(), sound.getsampwidth()) == (1, 44100, 2)
        assert abs(sound.getnframes() / 44100 - item["duration_seconds"]) < 0.00002
        samples = array.array("h", sound.readframes(sound.getnframes()))
        assert 1000 < max(abs(v) for v in samples) < 32767
print("Verified every expressive animal take and handclap against the licensed asset manifest.")

bank = json.loads((root / "Instruments/Bank.json").read_text())
assert len(bank) == 21  # Drums shares the independent kick and snare patches.
zones = [zone for patch in bank.values() for zone in patch["zones"]]
assert len(zones) == 169
assert all((root / "Instruments" / zone["file"]).stat().st_size > 512 for zone in zones)
assert (root / "HomeTheme.m4a").stat().st_size > 1024
print("Instrument library and ensemble home theme are bundled.")
