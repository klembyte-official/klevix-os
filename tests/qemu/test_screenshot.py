# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte

import struct
import sys
import unittest
import zlib
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from vm import ppm_to_png


def decode_png(png: bytes) -> tuple[int, int, bytes]:
    """Width, height and RGB rows (filter bytes removed) of a PNG written by ppm_to_png."""
    assert png[:8] == b"\x89PNG\r\n\x1a\n"
    pos, idat, header = 8, b"", None
    while pos < len(png):
        (length,) = struct.unpack(">I", png[pos : pos + 4])
        kind = png[pos + 4 : pos + 8]
        data = png[pos + 8 : pos + 8 + length]
        (crc,) = struct.unpack(">I", png[pos + 8 + length : pos + 12 + length])
        assert crc == zlib.crc32(kind + data), kind
        if kind == b"IHDR":
            header = struct.unpack(">IIBBBBB", data)
        elif kind == b"IDAT":
            idat += data
        pos += 12 + length
    width, height = header[0], header[1]
    raw = zlib.decompress(idat)
    rows = b"".join(raw[y * (width * 3 + 1) + 1 : (y + 1) * (width * 3 + 1)] for y in range(height))
    return width, height, rows


class PpmToPngTests(unittest.TestCase):
    def test_round_trip(self):
        pixels = bytes(range(2 * 3 * 3)) * 1  # 3 x 2 pixels
        ppm = b"P6\n3 2\n255\n" + pixels
        width, height, png = ppm_to_png(ppm)
        self.assertEqual((width, height), (3, 2))
        self.assertEqual(decode_png(png), (3, 2, pixels))

    def test_header_comments_and_spacing(self):
        pixels = b"\xff\x7a\x2f" * 4
        width, height, png = ppm_to_png(b"P6 # from QEMU\n 2  2\n# depth\n255\n" + pixels)
        self.assertEqual(decode_png(png), (2, 2, pixels))

    def test_rejects_other_formats(self):
        with self.assertRaises(ValueError):
            ppm_to_png(b"P3\n1 1\n255\n0 0 0\n")
        with self.assertRaises(ValueError):
            ppm_to_png(b"P6\n4 4\n255\n\x00\x00")


if __name__ == "__main__":
    unittest.main()
