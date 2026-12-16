import struct
import tempfile
import unittest
from pathlib import Path

from mt7925_preflight import FIRMWARE, patch_regions, preflight, ram_regions


class PreflightTests(unittest.TestCase):
    def test_patch_bounds(self):
        p = bytearray(192)
        struct.pack_into(">I", p, 44, 1)
        struct.pack_into(">6I", p, 96, 2, 160, 32, 0x10000, 30, 0)
        self.assertEqual(patch_regions(p)[0]["length"], 30)
        for offset in (0, 159, 161, 192, 0xffffffff):
            struct.pack_into(">I", p, 100, offset)
            with self.assertRaises(ValueError):
                patch_regions(p)

    def test_patch_overlap(self):
        p = bytearray(256)
        struct.pack_into(">I", p, 44, 2)
        struct.pack_into(">6I", p, 96, 2, 224, 16, 0x10000, 16, 0)
        struct.pack_into(">6I", p, 160, 2, 232, 16, 0x20000, 16, 0)
        with self.assertRaisesRegex(ValueError, "overlapping"):
            patch_regions(p)

    def test_ram_metadata_is_not_transferred(self):
        b = bytearray(8 + 80 + 36)
        b[-36:-32] = bytes([0x18, 0, 2, 2])
        struct.pack_into("<IIB", b, 8 + 16, 0x10000, 4, 1)
        struct.pack_into("<IIB", b, 8 + 40 + 16, 0, 4, 0x40)
        self.assertEqual([r["transfer"] for r in ram_regions(b)], [True, False])
        struct.pack_into("<I", b, 8 + 40 + 20, 5)
        with self.assertRaises(ValueError):
            ram_regions(b)

    def test_ram_vendor_build_metadata_is_not_transferred(self):
        payload = bytes(4)
        metadata = b"#" * 16 + struct.pack("<I", 3) + b"tag" + b"#" * 16
        table = bytearray(40 + 36)
        struct.pack_into("<IIB", table, 16, 0x10000, 4, 1)
        table[-36:-32] = bytes([0x18, 0, 1, 2])
        self.assertEqual(ram_regions(payload + metadata + table)[0]["length"], 4)
        with self.assertRaisesRegex(ValueError, "build metadata"):
            ram_regions(payload + metadata[:-1] + table)

    def test_reject_truncated_and_unpinned_files(self):
        with self.assertRaises(ValueError):
            patch_regions(bytes(95))
        with self.assertRaises(ValueError):
            ram_regions(bytes(35))
        with tempfile.TemporaryDirectory() as folder:
            d = Path(folder)
            (d / FIRMWARE[0][0]).write_bytes(bytes(FIRMWARE[0][1]))
            with self.assertRaisesRegex(ValueError, "SHA-256"):
                preflight(d)


if __name__ == "__main__":
    unittest.main()
