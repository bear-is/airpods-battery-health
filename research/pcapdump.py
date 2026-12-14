"""Dump packets from a classic pcap file: index, direction guess, length, hex, and ASCII runs."""
import struct, sys, re

def read_pcap(path):
    with open(path, 'rb') as f:
        data = f.read()
    magic = data[:4]
    if magic in (b'\xd4\xc3\xb2\xa1', b'\x4d\x3c\xb2\xa1'):
        e = '<'
    elif magic in (b'\xa1\xb2\xc3\xd4', b'\xa1\xb2\x3c\x4d'):
        e = '>'
    else:
        raise SystemExit(f'not a classic pcap: {magic.hex()}')
    _, vmaj, vmin, _, _, snap, linktype = struct.unpack(e + 'IHHiIII', data[:24])
    off, pkts = 24, []
    while off + 16 <= len(data):
        ts, tus, incl, orig = struct.unpack(e + 'IIII', data[off:off + 16])
        off += 16
        pkts.append((ts, tus, data[off:off + incl]))
        off += incl
    return linktype, pkts

def ascii_runs(b, n=5):
    return [m.decode() for m in re.findall(rb'[ -~]{%d,}' % n, b)]

if __name__ == '__main__':
    path = sys.argv[1]
    maxhex = int(sys.argv[2]) if len(sys.argv) > 2 else 48
    lt, pkts = read_pcap(path)
    print(f'linktype={lt} packets={len(pkts)}')
    for i, (ts, tus, p) in enumerate(pkts):
        runs = ascii_runs(p)
        print(f'#{i:03d} t={ts}.{tus:06d} len={len(p)} {p[:maxhex].hex(" ")}' + (f'  ascii={runs[:4]}' if runs else ''))
