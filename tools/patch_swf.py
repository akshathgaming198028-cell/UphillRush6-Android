#!/usr/bin/env python3
"""Patch the known Uphill Rush 6 SWF in the build workspace only.

Enables the game's Stage3D capability path and makes its checker test the
actual Stage3D slot Starling uses on AIR. The original source SWF is untouched.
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

    # Root.AUTO_SWITCH_STAGE3D: change its exact pushfalse initializer to pushtrue.
    false_pattern = b"\x5e" + u30(FRAME1_MULTINAME_AUTO_SWITCH) + b"\x27\x61" + u30(FRAME1_MULTINAME_AUTO_SWITCH)
    true_pattern = b"\x5e" + u30(FRAME1_MULTINAME_AUTO_SWITCH) + b"\x26\x61" + u30(FRAME1_MULTINAME_AUTO_SWITCH)

    # Stage3dChecker.checkStage3DEnable originally skips the actual context
    # test when ExternalInterface is unavailable (as it is in AIR), and then
    # assumes Stage3D is available. Replace that branch with NOPs and test
    # stage.stage3Ds[0], the slot used by Starling's default constructor.
    checker_before = bytes.fromhex(
        "12 3f 00 00 5e 97 6e 60 96 6e 66 c0 84 01 24 01 66 bc 84 01"
    )
    checker_after = bytes.fromhex(
        "02 02 02 02 5e 97 6e 60 96 6e 66 c0 84 01 24 00 66 bc 84 01"
    )

    position = tag_start(body)
    auto_switch_patched = 0
    checker_patched = 0
    abc_names = []

    while position + 2 <= len(body):
        header = struct.unpack_from("<H", body, position)[0]
        position += 2
        tag_code = header >> 6
        length = header & 0x3F
        if length == 0x3F:
            length = struct.unpack_from("<I", body, position)[0]
            position += 4

        payload_start = position
        payload_end = payload_start + length
        if payload_end > len(body):
            raise ValueError("Malformed SWF tag length")

        if tag_code == 82:  # DoABC
            name_start = payload_start + 4
            name_end = body.find(0, name_start, payload_end)
            if name_end < 0:
                raise ValueError("Malformed DoABC tag name")
            name = bytes(body[name_start:name_end]).decode("utf-8", "replace")
            abc_names.append(name)
            abc_start = name_end + 1

            if name == "frame1":
                before = body.count(false_pattern, abc_start, payload_end)
                after = body.count(true_pattern, abc_start, payload_end)
                if before != 1 or after != 0:
                    raise ValueError(
                        f"Expected one AUTO_SWITCH_STAGE3D=false initializer; false={before}, true={after}"
                    )
                hit = body.find(false_pattern, abc_start, payload_end)
                body[hit + len(b"\x5e" + u30(FRAME1_MULTINAME_AUTO_SWITCH))] = 0x26
                if body.count(true_pattern, abc_start, payload_end) != 1:
                    raise ValueError("AUTO_SWITCH_STAGE3D patch verification failed")
                auto_switch_patched += 1

            elif name == "frame3":
                before = body.count(checker_before, abc_start, payload_end)
                after = body.count(checker_after, abc_start, payload_end)
                if before != 1 or after != 0:
                    raise ValueError(
                        f"Expected one AIR Stage3D checker patch point; before={before}, after={after}"
                    )
                hit = body.find(checker_before, abc_start, payload_end)
                body[hit:hit + len(checker_before)] = checker_after
                if body.count(checker_after, abc_start, payload_end) != 1:
                    raise ValueError("Stage3D checker patch verification failed")
                checker_patched += 1

        position = payload_end
        if tag_code == 0:
            break

    if abc_names != ["frame1", "frame2", "frame3"] or auto_switch_patched != 1 or checker_patched != 1:
        raise ValueError(
            f"Unexpected SWF ABC layout or patch counts: {abc_names}, "
            f"auto_switch={auto_switch_patched}, checker={checker_patched}"
        )

    output = b"CWS" + bytes([version]) + struct.pack("<I", declared_length) + zlib.compress(bytes(body), 9)
    pathlib.Path(destination).parent.mkdir(parents=True, exist_ok=True)
    pathlib.Path(destination).write_bytes(output)
    print(
        "Patched build copy: Stage3D capability check now tests the Starling context; "
        f"original asset unchanged, bytes={len(output)}, SHA-1={sha1}"
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("source")
    parser.add_argument("destination")
    args = parser.parse_args()
    patch_swf(args.source, args.destination)
