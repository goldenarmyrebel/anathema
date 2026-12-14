from pathlib import Path
import tempfile
import unittest
import wave

from check_playback import check


class PlaybackTests(unittest.TestCase):
    def test_evidence(self):
        serial = "AnathemaHDA: start, SDCTL 00000000\nZPING_EXIT=0\n"
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "audio.wav"
            for count in (0, 1, 480):
                with wave.open(str(path), "wb") as f:
                    f.setparams((2, 2, 48000, 0, "NONE", ""))
                    f.writeframes(bytes(400) + b"\x00\x80\x00\x00" * count)
                result = check(path, serial)
                self.assertEqual(result["passed"], count == 480)
                self.assertEqual(result["active_frames"], count)
            self.assertEqual(result["peak"], [32768, 0])
            self.assertEqual(result["first_active"], 100)
            for incomplete in ("", serial + "panic(cpu", serial.replace("EXIT=0", "EXIT=1")):
                self.assertFalse(check(path, incomplete)["passed"])
            path.write_bytes(path.read_bytes()[:-4])
            with self.assertRaises(ValueError):
                check(path, serial)
