"""Black-box CLI checks. Run with python3 tests/roundtrip.py after building marrow."""

import hashlib
import json
import math
import os
from pathlib import Path
import struct
import subprocess
import tempfile
import unittest
import wave


MARROW = Path(os.environ.get("MARROW_BINARY", Path(__file__).resolve().parents[1] / "marrow"))


def write_asset(path, asset_id, rate, frames):
    channels = len(frames[0])
    pack = struct.Struct("<" + "h" * channels).pack
    with wave.open(str(path), "wb") as wav:
        wav.setparams((channels, 2, rate, 0, "NONE", "not compressed"))
        wav.writeframes(b"".join(pack(*frame) for frame in frames))
    return dict(id=asset_id, path=str(path), label=path.name,
                hash=hashlib.sha256(path.read_bytes()).hexdigest(),
                rate=rate, channels=channels, frames=len(frames))


def expected_mix():
    # 120 BPM => 25 output frames/tick. Upsampling a linear ramp by two
    # yields its half steps, holding the final sample at the exclusive trim.
    for frame in range(5050):
        mono = 0 if frame < 50 else -5000 + 2 * min(frame - 50, 4998)
        if 500 <= frame < 4800:
            yield mono + 3000, mono - 7000
        else:
            yield mono, mono


class RoundTrip(unittest.TestCase):
    def cli(self, *args, error=None):
        result = subprocess.run([MARROW, *args], capture_output=True, text=True, timeout=15)
        self.assertEqual(result.returncode, 0 if error is None else 1,
                         f"{args}: {result.stdout} {result.stderr}")
        if error is not None:
            self.assertIn(error, result.stderr)

    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="marrow mix ")
        self.addCleanup(temp.cleanup)
        root = Path(temp.name).resolve()
        self.project = root / "session.json"
        self.output = root / "mix.wav"
        self.mono = root / "mono.wav"
        self.stereo = root / "stereo.wav"
        self.cli("new", self.project)
        self.doc = json.loads(self.project.read_bytes())
        self.assertEqual(self.doc["schema"], 1)
        self.assertEqual(self.doc["clips"], [])
        self.assertEqual(self.doc["assets"], [])
        track = self.doc["tracks"][0]["id"]
        first = self.doc["next"]
        # Loud guards on both sides make any out-of-range read audible.
        ramp = [(23000,)] + [(4 * i - 5000,) for i in range(2500)] + [(-23000,)]
        stereo = [(21000, 21000)] * 3 + [(3000, -7000)] * 4300 + [(22000, 22000)]
        self.doc.update(bpm=120.0, left=11, right=194, looping=False, next=first + 4,
                        assets=[write_asset(self.mono, first, 24000, ramp),
                                write_asset(self.stereo, first + 1, 48000, stereo)],
                        clips=[dict(id=first + 2, track=track, asset=first,
                                    tick=2, first=1, end=2501),
                               dict(id=first + 3, track=track, asset=first + 1,
                                    tick=20, first=3, end=4303)])
        self.save()

    def save(self):
        self.project.write_text(json.dumps(self.doc), encoding="utf-8")

    def check_mix(self, expected, *flags):
        self.cli("render", self.project, self.output, *flags)
        with wave.open(str(self.output), "rb") as wav:
            self.assertEqual(wav.getparams()[:4], (2, 2, 48000, len(expected)))
            self.assertEqual(wav.getcomptype(), "NONE")
            data = wav.readframes(len(expected))
        self.assertEqual(len(data), 4 * len(expected))
        for i, (actual, want) in enumerate(zip(struct.iter_unpack("<hh", data), expected)):
            # Allow one PCM unit for float conversion and requantization.
            for channel in (0, 1):
                self.assertAlmostEqual(actual[channel], want[channel], delta=1,
                                       msg=f"frame {i}, channel {channel}")

    def test_two_source_pattern_follows_tempo_without_stretching_drum_hits(self):
        first = self.doc["assets"][0]["id"]
        pads = [dict(asset=first, first=1, end=2501, decay=0),
                dict(asset=first + 1, first=3, end=4303, decay=0)] + [{} for _ in range(14)]
        notes = [dict(pad=0, step=0, velocity=127), dict(pad=1, step=1, velocity=127, shift=-8)]
        self.doc.update(clips=[], kit=dict(pads=pads), patterns=[dict(id=first+2, swing=60, notes=notes)],
                        blocks=[dict(id=first+3, pattern=first+2, track=3, tick=0, repeats=2)])
        for bpm, per_tick in [(120, 25), (150, 20)]:
            self.doc["bpm"] = bpm
            self.save()
            self.cli("render", self.project, self.output)
            with wave.open(str(self.output), "rb") as wav:
                size = 3840 * per_tick
                self.assertEqual(wav.getnframes(), 2 * size)
                for start in (0, size):
                    # The 24 kHz ramp still spans 5000 frames; only the second
                    # hit's start shifts in wall time with the swung grid.
                    for offset, pair in [(0, (-5000, -5000)), (4999, (4996, 4996)),
                                         (5000, (0, 0)), (280*per_tick-1, (0, 0)),
                                         (280*per_tick, (3000, -7000)), (280*per_tick+4300, (0, 0))]:
                        wav.setpos(start + offset)
                        for actual, expected in zip(struct.unpack("<hh", wav.readframes(1)), pair):
                            self.assertAlmostEqual(actual, expected, delta=1)
            self.output.unlink()
        self.doc["blocks"][0]["pattern"] = 9999
        self.save()
        self.reject_render("Invalid or unreadable project")

    def test_sync_and_repitch_rearrange_a_bar_at_the_end_of_a_long_pattern(self):
        # Two distinct halves make restarting the sample at a split detectable.
        tone = [(round(8000 * math.sin(2 * math.pi * hz * i / 48000)),)
                for hz in (220, 440) for i in range(24000)]
        asset = write_asset(self.mono, 5, 48000, tone)
        pads = [dict(asset=5, end=48000, sync=mode, duration=3840, decay=0)
                for mode in (1, 2)] + [{}] * 14
        notes = [dict(pad=0, step=0, offset=1920), dict(pad=1, step=496)]
        self.doc.update(assets=[asset], clips=[], next=8, bpm=120, kit=dict(pads=pads),
                        patterns=[dict(id=6, steps=512, notes=notes)],
                        blocks=[dict(id=7, pattern=6, track=1, tick=0)])
        self.save()
        self.cli("render", self.project, self.output)
        with wave.open(str(self.output), "rb") as wav:
            self.assertEqual(wav.getnframes(), 32 * 96000)
            for start, hz in [(0, 440), (48000, 0), (31 * 96000, 110), (31 * 96000 + 48000, 220)]:
                wav.setpos(start + 12000)
                left = [l for l, _ in struct.iter_unpack("<hh", wav.readframes(24000))]
                crossings = sum(a < 0 <= b for a, b in zip(left, left[1:]))
                self.assertAlmostEqual(crossings * 2, hz, delta=4)

    def test_track_pitch_changes_frequency_without_moving_clip_or_pattern(self):
        tone = [(round(8000 * math.sin(2 * math.pi * 220 * i / 48000)),) for i in range(48000)]
        asset = write_asset(self.mono, 5, 48000, tone)
        self.doc["tracks"][0]["pitch"] = 12
        self.doc["tracks"][1]["pitch"] = -12
        self.doc.update(assets=[asset], next=10,
                        clips=[dict(id=6, track=1, asset=5, tick=0, end=48000),
                               dict(id=7, track=3, asset=5, tick=1920, end=48000)],
                        kit=dict(pads=[dict(asset=5, end=48000)] + [{}] * 15),
                        patterns=[dict(id=8, notes=[dict(pad=0, step=0)])],
                        blocks=[dict(id=9, pattern=8, track=2, tick=3840)])
        self.save()
        self.cli("render", self.project, self.output)
        with wave.open(str(self.output), "rb") as wav:
            self.assertEqual(wav.getnframes(), 192000)
            for start, hz in [(0, 440), (48000, 220), (96000, 110)]:
                wav.setpos(start + 12000)
                samples = [l for l, r in struct.iter_unpack("<hh", wav.readframes(24000))]
                crossings = sum(a < 0 <= b for a, b in zip(samples, samples[1:]))
                self.assertAlmostEqual(crossings * 2, hz, delta=4)

    def test_resample_trim_and_overlap(self):
        self.check_mix(list(expected_mix()))

    def test_loop_uses_absolute_exclusive_bounds(self):
        self.check_mix(list(expected_mix())[275:4850], "--loop")

    def reject_render(self, message):
        self.cli("render", self.project, self.output, error=message)
        self.assertFalse(self.output.exists())

    def test_warped_ramp_at_pin_and_block_boundaries(self):
        # Source 1..2501 over 5000 output frames, pinned 1000 source
        # frames in at output 3000. Both sides use absolute source phase.
        self.doc["clips"] = self.doc["clips"][:1]
        self.doc["clips"][0].update(target=200, markers=[dict(source=1001, tick=120)])
        self.save()
        expected = [(0, 0)] * 50
        for i in range(5000):
            source = i / 3 if i < 3000 else 1000 + (i - 3000) * 0.75
            value = round(-5000 + min(source, 2499) * 4)
            expected.append((value, value))
        self.check_mix(expected)
        self.check_mix(expected[275:4850], "--loop")

    def test_invalid_pins_are_not_rendered(self):
        clip = self.doc["clips"][0]
        for pins in [[(1, 2)], [(2, 0)], [(2501, 20)], [(1001, 200)],
                     [(1001, 70), (900, 80)], [(1001, 70), (1002, 70)]]:
            clip.update(target=200, markers=[dict(source=f, tick=t) for f, t in pins])
            self.save()
            self.reject_render("Invalid or unreadable project")

    def test_missing_audio(self):
        self.mono.unlink()
        self.reject_render("Missing or unsupported")

    def test_invalid_audio(self):
        self.stereo.write_bytes(b"not a WAV file")
        self.doc["assets"][1]["hash"] = hashlib.sha256(self.stereo.read_bytes()).hexdigest()
        self.save()
        self.reject_render("Missing or unsupported")

    def test_wrong_hash(self):
        self.doc["assets"][0]["hash"] = "0" * 64
        self.save()
        self.reject_render("File changed")

    def test_invalid_project(self):
        self.doc["clips"][0]["end"] = self.doc["assets"][0]["frames"] + 1
        self.save()
        self.reject_render("Invalid or unreadable project")

    def test_source_alias_cannot_overwrite_the_real_recording(self):
        alias = self.mono.with_name("alias.wav")
        alias.symlink_to(self.mono)
        self.doc["assets"][0]["path"] = str(alias)
        self.save()
        before = self.mono.read_bytes()
        self.cli("render", self.project, self.mono, error="Cannot overwrite input")
        self.assertEqual(self.mono.read_bytes(), before)

    def test_project_alias_cannot_overwrite_the_real_document(self):
        alias = self.project.with_name("alias.json")
        alias.symlink_to(self.project)
        before = self.project.read_bytes()
        self.cli("render", alias, self.project, error="Cannot overwrite input")
        self.assertEqual(self.project.read_bytes(), before)

    def test_cannot_overwrite_inputs(self):
        for path in (self.project, self.mono, self.stereo):
            with self.subTest(path=path.name):
                before = path.read_bytes()
                self.cli("render", self.project, path, error="Cannot overwrite input")
                self.assertEqual(path.read_bytes(), before)
        before = self.project.read_bytes()
        self.cli("new", self.project, error="Choose a new project path")
        self.assertEqual(self.project.read_bytes(), before)


if __name__ == "__main__":
    unittest.main(verbosity=2)
