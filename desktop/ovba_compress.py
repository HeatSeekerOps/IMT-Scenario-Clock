"""Correct MS-OVBA (2.4.1) compressor."""
import struct

def _copy_params(diff):
    bit_count = 4
    while (1 << bit_count) < diff:
        bit_count += 1
    bit_count = max(bit_count, 4)
    length_mask = 0xFFFF >> bit_count
    return bit_count, length_mask + 3

def _compress_chunk(data):
    out = bytearray()
    pos = 0
    n = len(data)
    while pos < n:
        flag_index = len(out)
        out.append(0)
        flag = 0
        for bit in range(8):
            if pos >= n:
                break
            diff = pos
            best_len, best_off = 0, 0
            if diff > 0:
                bit_count, max_len = _copy_params(diff)
                max_off = 1 << bit_count  # offsets 1..2^bitCount, limited by diff
                start = max(0, pos - max_off)
                for cand in range(pos - 1, start - 1, -1):
                    l = 0
                    while (l < max_len and pos + l < n and data[cand + l] == data[pos + l]):
                        l += 1
                    if l > best_len:
                        best_len, best_off = l, pos - cand
                        if l == max_len:
                            break
            if best_len >= 3:
                bit_count, _ = _copy_params(diff)
                token = ((best_off - 1) << (16 - bit_count)) | (best_len - 3)
                out += struct.pack('<H', token)
                flag |= (1 << bit)
                pos += best_len
            else:
                out.append(data[pos])
                pos += 1
        out[flag_index] = flag
    return bytes(out)

def compress(data: bytes) -> bytes:
    out = bytearray(b'\x01')
    for i in range(0, len(data), 4096):
        chunk = data[i:i + 4096]
        comp = _compress_chunk(chunk)
        if len(comp) <= 4096:
            hdr = (len(comp) + 2 - 3) | (0b011 << 12) | 0x8000
            out += struct.pack('<H', hdr) + comp
        else:
            raw = chunk.ljust(4096, b'\x00')
            out += struct.pack('<H', 4095 | (0b011 << 12)) + raw
    return bytes(out)
