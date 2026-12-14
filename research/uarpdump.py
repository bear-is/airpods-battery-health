"""Decode uarpd endpoint pcaps (linktype 157).
Record layout seen so far: 22-byte header (03000000 1700 + 16-byte endpoint UUID), 4 zero bytes,
1 direction byte (00 = iPhone->accessory, 01 = accessory->iPhone), then a UARP message:
type u16 BE, payload length u16 BE, message id u16 BE, payload."""
import struct, sys, re, collections
sys.path.insert(0, sys.argv[0].rsplit('/', 1)[0])
from pcapdump import read_pcap

SERIAL = re.compile(rb'[A-Z0-9]{10,12}')

def records(path):
    _, pkts = read_pcap(path)
    for ts, tus, p in pkts:
        d = p[26]
        t, ln, mid = struct.unpack('>HHH', p[27:33])
        yield ts + tus / 1e6, d, t, ln, mid, p[33:33 + ln]

def scrub(b):
    return SERIAL.sub(lambda m: b'#' * len(m.group()), b)

if __name__ == '__main__':
    path, mode = sys.argv[1], (sys.argv[2] if len(sys.argv) > 2 else 'list')
    recs = list(records(path))
    if mode == 'list':
        for ts, d, t, ln, mid, pl in recs:
            a = re.findall(rb'[ -~]{4,}', scrub(pl))
            print(f"{'P>A' if d == 0 else 'A>P'} type=0x{t:04x} len={ln:4d} id={mid:5d} {scrub(pl)[:40].hex(' ')}" + (f'  {[x.decode() for x in a[:3]]}' if a else ''))
    elif mode == 'types':
        c = collections.Counter((('P>A' if d == 0 else 'A>P'), f'0x{t:04x}') for _, d, t, *_ in recs)
        for k, v in sorted(c.items()): print(k, v)
    elif mode == 'asset':
        # concatenate payloads of a given message type, skipping a fixed header length
        t_want, skip = int(sys.argv[3], 16), int(sys.argv[4])
        blob = b''.join(pl[skip:] for _, d, t, ln, mid, pl in recs if t == t_want)
        sys.stdout.buffer.write(blob)
