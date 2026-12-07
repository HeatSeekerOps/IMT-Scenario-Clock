"""Procedural QR encoder (byte mode) written to mirror the VBA port line by line.
Arrays are 0-based lists; integer division and bit ops kept explicit."""

ECC_L = [-1, 7, 10, 15, 20, 26, 18, 20, 24, 30, 18, 20, 24, 26, 30, 22, 24, 28, 30, 28, 28, 28, 28, 30, 30, 26, 28, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30]
ECC_M = [-1, 10, 16, 26, 18, 24, 16, 18, 22, 22, 26, 30, 22, 22, 24, 24, 28, 28, 26, 26, 26, 26, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28]
BLK_L = [-1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 4, 4, 4, 4, 4, 6, 6, 6, 6, 7, 8, 8, 9, 9, 10, 12, 12, 12, 13, 14, 15, 16, 17, 18, 19, 19, 20, 21, 22, 24, 25]
BLK_M = [-1, 1, 1, 1, 2, 2, 4, 4, 4, 5, 5, 5, 8, 9, 9, 10, 10, 11, 13, 14, 16, 17, 17, 18, 20, 21, 23, 25, 26, 28, 29, 31, 33, 35, 37, 38, 40, 43, 45, 47, 49]
# format bits: L=1, M=0
ECL_BITS = {'L': 1, 'M': 0}


def ecc_per_block(ecl, ver):
    return ECC_L[ver] if ecl == 'L' else ECC_M[ver]


def num_blocks(ecl, ver):
    return BLK_L[ver] if ecl == 'L' else BLK_M[ver]


def raw_modules(ver):
    r = (16 * ver + 128) * ver + 64
    if ver >= 2:
        na = ver // 7 + 2
        r -= (25 * na - 10) * na - 55
        if ver >= 7:
            r -= 36
    return r


def data_codewords(ecl, ver):
    return raw_modules(ver) // 8 - ecc_per_block(ecl, ver) * num_blocks(ecl, ver)


def gf_mul(x, y):
    z = 0
    for i in range(7, -1, -1):
        z = (z << 1) ^ ((z >> 7) * 0x11D)
        z &= 0xFF
        if (y >> i) & 1:
            z ^= x
    return z


def rs_divisor(degree):
    res = [0] * degree
    res[degree - 1] = 1
    root = 1
    for _ in range(degree):
        for j in range(degree):
            res[j] = gf_mul(res[j], root)
            if j + 1 < degree:
                res[j] ^= res[j + 1]
        root = gf_mul(root, 0x02)
    return res


def rs_remainder(data, div):
    deg = len(div)
    res = [0] * deg
    for b in data:
        factor = b ^ res[0]
        res = res[1:] + [0]
        for i in range(deg):
            res[i] ^= gf_mul(div[i], factor)
    return res


def encode(data: bytes):
    n = len(data)
    ver = 0
    for v in range(1, 41):
        cc_bits = 8 if v <= 9 else 16
        if 4 + cc_bits + 8 * n <= data_codewords('L', v) * 8:
            ver = v
            break
    if ver == 0:
        raise ValueError('too long')
    ecl = 'L'
    cc_bits = 8 if ver <= 9 else 16
    if 4 + cc_bits + 8 * n <= data_codewords('M', ver) * 8:
        ecl = 'M'

    cap_bits = data_codewords(ecl, ver) * 8
    bits = []

    def append(val, length):
        for i in range(length - 1, -1, -1):
            bits.append((val >> i) & 1)

    append(4, 4)
    append(n, cc_bits)
    for b in data:
        append(b, 8)
    append(0, min(4, cap_bits - len(bits)))
    append(0, (8 - len(bits) % 8) % 8)
    pad = 0xEC
    while len(bits) < cap_bits:
        append(pad, 8)
        pad ^= 0xEC ^ 0x11
    cw = [0] * (len(bits) // 8)
    for i, bit in enumerate(bits):
        cw[i >> 3] |= bit << (7 - (i & 7))

    # interleave with ECC
    nb = num_blocks(ecl, ver)
    ecl_len = ecc_per_block(ecl, ver)
    raw_cw = raw_modules(ver) // 8
    n_short = nb - raw_cw % nb
    short_len = raw_cw // nb
    div = rs_divisor(ecl_len)
    blocks = []
    k = 0
    for i in range(nb):
        dlen = short_len - ecl_len + (0 if i < n_short else 1)
        dat = cw[k:k + dlen]
        k += dlen
        ecc = rs_remainder(dat, div)
        if i < n_short:
            dat = dat + [None]
        blocks.append(dat + ecc)
    result = []
    for i in range(len(blocks[0])):
        for j in range(nb):
            if i != short_len - ecl_len or j >= n_short:
                result.append(blocks[j][i])

    size = ver * 4 + 17
    mod = [[0] * size for _ in range(size)]
    fn = [[False] * size for _ in range(size)]

    def setf(x, y, dark):
        mod[y][x] = 1 if dark else 0
        fn[y][x] = True

    for i in range(size):
        setf(6, i, i % 2 == 0)
        setf(i, 6, i % 2 == 0)

    def finder(cx, cy):
        for dy in range(-4, 5):
            for dx in range(-4, 5):
                d = max(abs(dx), abs(dy))
                x, y = cx + dx, cy + dy
                if 0 <= x < size and 0 <= y < size:
                    setf(x, y, d != 2 and d != 4)

    finder(3, 3)
    finder(size - 4, 3)
    finder(3, size - 4)

    # alignment
    if ver == 1:
        pos = []
    else:
        na = ver // 7 + 2
        step = (ver * 8 + na * 3 + 5) // (na * 4 - 4) * 2
        pos = [6]
        p = size - 7
        tail = []
        for _ in range(na - 1):
            tail.insert(0, p)
            p -= step
        pos += tail
    na = len(pos)
    for i in range(na):
        for j in range(na):
            if (i == 0 and j == 0) or (i == 0 and j == na - 1) or (i == na - 1 and j == 0):
                continue
            for dy in range(-2, 3):
                for dx in range(-2, 3):
                    setf(pos[i] + dx, pos[j] + dy, max(abs(dx), abs(dy)) != 1)

    def draw_format(mask):
        data5 = ECL_BITS[ecl] << 3 | mask
        rem = data5
        for _ in range(10):
            rem = (rem << 1) ^ ((rem >> 9) * 0x537)
        bitsf = (data5 << 10 | rem) ^ 0x5412
        for i in range(0, 6):
            setf(8, i, (bitsf >> i) & 1)
        setf(8, 7, (bitsf >> 6) & 1)
        setf(8, 8, (bitsf >> 7) & 1)
        setf(7, 8, (bitsf >> 8) & 1)
        for i in range(9, 15):
            setf(14 - i, 8, (bitsf >> i) & 1)
        for i in range(0, 8):
            setf(size - 1 - i, 8, (bitsf >> i) & 1)
        for i in range(8, 15):
            setf(8, size - 15 + i, (bitsf >> i) & 1)
        setf(8, size - 8, True)

    draw_format(0)  # reserve
    if ver >= 7:
        rem = ver
        for _ in range(12):
            rem = (rem << 1) ^ ((rem >> 11) * 0x1F25)
        vb = ver << 12 | rem
        for i in range(18):
            bit = (vb >> i) & 1
            a = size - 11 + i % 3
            b = i // 3
            setf(a, b, bit)
            setf(b, a, bit)

    # data placement
    i = 0
    total_bits = len(result) * 8
    right = size - 1
    while right >= 1:
        if right == 6:
            right = 5
        for vert in range(size):
            for j in range(2):
                x = right - j
                upward = ((right + 1) & 2) == 0
                y = size - 1 - vert if upward else vert
                if not fn[y][x] and i < total_bits:
                    mod[y][x] = (result[i >> 3] >> (7 - (i & 7))) & 1
                    i += 1
        right -= 2

    def apply_mask(m):
        for y in range(size):
            for x in range(size):
                if fn[y][x]:
                    continue
                if m == 0: inv = (x + y) % 2 == 0
                elif m == 1: inv = y % 2 == 0
                elif m == 2: inv = x % 3 == 0
                elif m == 3: inv = (x + y) % 3 == 0
                elif m == 4: inv = (x // 3 + y // 2) % 2 == 0
                elif m == 5: inv = x * y % 2 + x * y % 3 == 0
                elif m == 6: inv = (x * y % 2 + x * y % 3) % 2 == 0
                else: inv = ((x + y) % 2 + x * y % 3) % 2 == 0
                if inv:
                    mod[y][x] ^= 1

    def penalty():
        score = 0
        # runs and finder-like patterns, rows then columns
        for axis in range(2):
            for a in range(size):
                run_color = 0
                run_len = 0
                hist = [0] * 7
                for b in range(size):
                    c = mod[a][b] if axis == 0 else mod[b][a]
                    if c == run_color:
                        run_len += 1
                        if run_len == 5:
                            score += 3
                        elif run_len > 5:
                            score += 1
                    else:
                        add_hist(hist, run_len, size)
                        if run_color == 0:
                            score += count_finder(hist) * 40
                        run_color = c
                        run_len = 1
                score += terminate(hist, run_color, run_len, size) * 40
        for y in range(size - 1):
            for x in range(size - 1):
                c = mod[y][x]
                if c == mod[y][x + 1] and c == mod[y + 1][x] and c == mod[y + 1][x + 1]:
                    score += 3
        dark = sum(sum(r) for r in mod)
        total = size * size
        k = (abs(dark * 20 - total * 10) + total - 1) // total - 1
        score += k * 10
        return score

    best, best_pen = 0, None
    for m in range(8):
        apply_mask(m)
        draw_format(m)
        p = penalty()
        if best_pen is None or p < best_pen:
            best, best_pen = m, p
        apply_mask(m)
    apply_mask(best)
    draw_format(best)
    return mod, ver, ecl, best


def add_hist(hist, run_len, size):
    if hist[0] == 0:
        run_len += size
    for i in range(6, 0, -1):
        hist[i] = hist[i - 1]
    hist[0] = run_len


def count_finder(h):
    n = h[1]
    core = n > 0 and h[2] == n and h[3] == n * 3 and h[4] == n and h[5] == n
    return (1 if core and h[0] >= n * 4 and h[6] >= n else 0) + (1 if core and h[6] >= n * 4 and h[0] >= n else 0)


def terminate(hist, run_color, run_len, size):
    if run_color == 1:
        add_hist(hist, run_len, size)
        run_len = 0
    run_len += size
    add_hist(hist, run_len, size)
    return count_finder(hist)


# ---------------------------------------------------------------- snapshot

def utf8(s):
    out = bytearray()
    i = 0
    while i < len(s):
        c = ord(s[i])
        if c < 0x80:
            out.append(c)
        elif c < 0x800:
            out += bytes([0xC0 | c >> 6, 0x80 | c & 63])
        else:
            out += bytes([0xE0 | c >> 12, 0x80 | (c >> 6) & 63, 0x80 | c & 63])
        i += 1
    return bytes(out)


def stored_deflate(b):
    n = len(b)
    return bytes([1, n & 255, n >> 8, (~n) & 255, ((~n) >> 8) & 255]) + b


B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_'


def b64url(b):
    out = []
    for i in range(0, len(b), 3):
        chunk = b[i:i + 3]
        v = int.from_bytes(chunk + bytes(3 - len(chunk)), 'big')
        chars = [B64[(v >> 18) & 63], B64[(v >> 12) & 63], B64[(v >> 6) & 63], B64[v & 63]]
        out += chars[:len(chunk) + 1]
    return ''.join(out)
