#!/usr/bin/env python3
"""Apply the Android runtime patch to the known original Uphill Rush 6 SWF.

The source asset remains untouched. This patch enables the game's existing
Stage3D capability-detection path; unsupported devices retain the game's
Flash renderer fallback.
"""
import argparse
import hashlib
import pathlib
import struct
import zlib

EXPECTED_SHA1 = "d6d5c4cb55412f0bd5a61f519f351e8240ef257a"
FRAME1_MULTINAME_AUTO_SWITCH = 364


def u30(value):
    out = bytearray()
    while True:
        byte = value & 0x7F
        value >>= 7
        if value:
            byte |= 0x80
        out.append(byte)
        if not value:
            return bytes(out)


def tag_start(body):
    bit = 0

    def read_bits(count):
        nonlocal bit
        value = 0
        for _ in range(count):
            value = (value << 1) | ((body[bit // 8] >> (7 - bit % 8)) & 1)
            bit += 1
        return value

    nbits = read_bits(5)
    for _ in range(4):
        read_bits(nbits)
    # RECT, then frame-rate and frame-count fields.
    return ((bit + 7) // 8) + 4


def patch_swf(source, destination):
    original = pathlib.Path(source).read_bytes()
    sha1 = hashlib.sha1(original).hexdigest()
    if sha1 != EXPECTED_SHA1:
        raise ValueError(f"Unexpected source SWF SHA-1: {sha1}")

    if original[:3] != b"CWS":
        raise ValueError("Expected a zlib-compressed CWS SWF")

    version = original[3]
    declared_length = struct.unpack_from("<I", original, 4)[0]
    body = bytearray(zlib.decompress(original[8:]))
    if declared_length != len(body) + 8:
        raise ValueError("SWF declared length does not match decompressed body")

    # Root's AUTO_SWITCH_STAGE3D trait is multiname index 364 in this exact
    # SWF build. Change only its initializer from pushfalse to pushtrue.
    false_pattern = b"\x5e" + u30(FRAME1_MULTINAME_AUTO_SWITCH) + b"\x27" + b"\x61" + u30(FRAME1_MULTINAME_AUTO_SWITCH)
    true_pattern = b"\x5e" + u30(FRAME1_MULTINAME_AUTO_SWITCH) + b"\x26" + b"\x61" + u30(FRAME1_MULTINAME_AUTO_SWITCH)

    position = tag_start(body)
    patched = 0
    names = []

    while position + 2 <= len(body):
        header = struct.unpack_from("<H", body, position)[0]
        position += 2
        code = header >> 6
        length = header & 0x3F
        if length == 0x3F:
            length = struct.unpack_from("<I", body, position)[0]
            position += 4

        payload_start = position
        payload_end = payload_start + length
        if payload_end > len(body):
            raise ValueError("Malformed SWF tag length")

        if code == 82:  # DoABC
            name_start = payload_start + 4  # flags precede the null-terminated name
            name_end = body.find(0, name_start, payload_end)
            if name_end < 0:
                raise ValueError("Malformed DoABC tag name")
            name = bytes(body[name_start:name_end]).decode("utf-8", "replace")
            names.append(name)

            if name == "frame1":
                abc_start = name_end + 1
                false_count = body.count(false_pattern, abc_start, payload_end)
                true_count = body.count(true_pattern, abc_start, payload_end)
                if false_count != 1 or true_count != 0:
                    raise ValueError(
                        "Expected exactly one unpatched AUTO_SWITCH_STAGE3D=false initializer; "
                        f"found false={false_count}, true={true_count}"
                    )
                hit = body.find(false_pattern, abc_start, payload_end)
                body[hit + len(b"\x5e" + u30(FRAME1_MULTINAME_AUTO_SWITCH))] = 0x26
                if body.count(true_pattern, abc_start, payload_end) != 1:
                    raise ValueError("Stage3D initializer patch verification failed")
                patched += 1

        position = payload_end
        if code == 0:
            break

    if patched != 1 or names != ["frame1", "frame2", "frame3"]:
        raise ValueError(f"Unexpected ABC layout or patch count: names={names}, patched={patched}")

    output = b"CWS" + bytes([version]) + struct.pack("<I", declared_length) + zlib.compress(bytes(body), 9)
    pathlib.Path(destination).parent.mkdir(parents=True, exist_ok=True)
    pathlib.Path(destination).write_bytes(output)
    print(
        "Stage3D auto-detection enabled in the build copy; original asset unchanged. "
        f"SWF bytes={len(output)}, source SHA-1={sha1}"
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("source")
    parser.add_argument("destination")
    args = parser.parse_args()
    patch_swf(args.source, args.destination)
