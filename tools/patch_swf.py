#!/usr/bin/env python3
"""Patch the known Uphill Rush 6 SWF in the build workspace only.

Enables the game's Stage3D capability path, makes the AIR checker test the
actual Stage3D slot Starling uses, and skips portal SDK initialization for
the standalone offline Android build. The original source SWF is untouched.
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
    auto_false = b"\x5e" + u30(FRAME1_MULTINAME_AUTO_SWITCH) + b"\x27\x61" + u30(FRAME1_MULTINAME_AUTO_SWITCH)
    auto_true = b"\x5e" + u30(FRAME1_MULTINAME_AUTO_SWITCH) + b"\x26\x61" + u30(FRAME1_MULTINAME_AUTO_SWITCH)

    # SpilSetting.cinit explicitly resets __SKIP_SPIL_SDK__ to false. Set it
    # true, and remove the optional-language-package branch that could bypass
    # the skip flag in SpilSetting.init. GamatarSender already honors this flag.
    spil_false = bytes.fromhex("5e a9 03 27 61 a9 03")
    spil_true = bytes.fromhex("5e a9 03 26 61 a9 03")
    spil_bypass_before = bytes.fromhex(
        "77 76 2a 11 05 00 00 29 60 a4 03 76 12 01 00 00 47"
    )
    spil_bypass_after = bytes.fromhex(
        "77 76 2a 29 02 02 02 29 60 a4 03 76 12 01 00 00 47"
    )

    # Stage3dChecker.checkStage3DEnable originally skips the actual context
    # test when ExternalInterface is unavailable (as it is in AIR), and then
    # assumes Stage3D is available. Replace that branch with a stack-preserving pop/NOP sequence and test
    # stage.stage3Ds[0], the slot Starling's default constructor uses.
    checker_before = bytes.fromhex(
        "12 3f 00 00 5e 97 6e 60 96 6e 66 c0 84 01 24 01 66 bc 84 01"
    )
    checker_after = bytes.fromhex(
        "29 02 02 02 5e 97 6e 60 96 6e 66 c0 84 01 24 00 66 bc 84 01"
    )

    position = tag_start(body)
    auto_patched = 0
    spil_flag_patched = 0
    spil_branch_patched = 0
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
                patterns = [
                    ("AUTO_SWITCH_STAGE3D", auto_false, auto_true),
                    ("Spil SDK skip flag", spil_false, spil_true),
                    ("Spil SDK force bypass", spil_bypass_before, spil_bypass_after),
                ]
                for label, before_pattern, after_pattern in patterns:
                    before_count = body.count(before_pattern, abc_start, payload_end)
                    after_count = body.count(after_pattern, abc_start, payload_end)
                    if before_count != 1 or after_count != 0:
                        raise ValueError(
                            f"Expected one unpatched {label} site; "
                            f"before={before_count}, after={after_count}"
                        )
                    hit = body.find(before_pattern, abc_start, payload_end)
                    if label == "AUTO_SWITCH_STAGE3D":
                        body[hit + len(b"\x5e" + u30(FRAME1_MULTINAME_AUTO_SWITCH))] = 0x26
                        auto_patched += 1
                    elif label == "Spil SDK skip flag":
                        body[hit + 3] = 0x26
                        spil_flag_patched += 1
                    else:
                        body[hit:hit + len(before_pattern)] = after_pattern
                        spil_branch_patched += 1
                    if body.count(after_pattern, abc_start, payload_end) != 1:
                        raise ValueError(f"{label} patch verification failed")

            elif name == "frame3":
                before_count = body.count(checker_before, abc_start, payload_end)
                after_count = body.count(checker_after, abc_start, payload_end)
                if before_count != 1 or after_count != 0:
                    raise ValueError(
                        f"Expected one AIR Stage3D checker patch point; "
                        f"before={before_count}, after={after_count}"
                    )
                hit = body.find(checker_before, abc_start, payload_end)
                body[hit:hit + len(checker_before)] = checker_after
                if body.count(checker_after, abc_start, payload_end) != 1:
                    raise ValueError("Stage3D checker patch verification failed")
                checker_patched += 1

        position = payload_end
        if tag_code == 0:
            break

    counts = (auto_patched, spil_flag_patched, spil_branch_patched, checker_patched)
    if abc_names != ["frame1", "frame2", "frame3"] or counts != (1, 1, 1, 1):
        raise ValueError(f"Unexpected SWF ABC layout or patch counts: names={abc_names}, patches={counts}")

    output = b"CWS" + bytes([version]) + struct.pack("<I", declared_length) + zlib.compress(bytes(body), 9)
    pathlib.Path(destination).parent.mkdir(parents=True, exist_ok=True)
    pathlib.Path(destination).write_bytes(output)
    print(
        "Patched build copy: Stage3D context detection enabled; Spil/Gamatar SDK "
        "startup skipped for offline mode; original asset unchanged. "
        f"bytes={len(output)}, source SHA-1={sha1}"
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("source")
    parser.add_argument("destination")
    args = parser.parse_args()
    patch_swf(args.source, args.destination)
