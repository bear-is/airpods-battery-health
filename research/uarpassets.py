"""Reassemble UARP dynamic assets (type 0x0007 data responses) from uarpd pcaps and parse them
as UARP SuperBinaries: header, payload headers, metadata TLVs, payload TLVs.
0x0007 payload: status u16, assetID u16, offset u32, requested u16, returned u16, data."""
import struct, sys, re, collections
sys.path.insert(0, sys.argv[0].rsplit('/', 1)[0])
from uarpdump import records, scrub

def assets(path):
    tags, chunks = {}, collections.defaultdict(dict)
    for ts, d, t, ln, mid, pl in records(path):
        if t == 0x0005 and d == 1:      # accessory offers asset: tag, ..., asset id at end
            tags[struct.unpack('>H', pl[6:8])[0]] = (pl[:4].decode('ascii', 'replace'), pl)
        if t == 0x0007 and d == 1 and len(pl) >= 12:
            st, aid, off, req, got = struct.unpack('>HHIHH', pl[:12])
            chunks[aid][off] = pl[12:12 + got]
    out = {}
    for aid, parts in chunks.items():
        blob = b''
        for off in sorted(parts):
            if off == len(blob): blob += parts[off]
        out[aid] = blob
    return tags, out

def tlvs(b, off, end):
    res = []
    while off + 8 <= end:
        t, l = struct.unpack('>II', b[off:off + 8])
        res.append((t, b[off + 8:off + 8 + l])); off += 8 + l
    return res

def show_val(v):
    if all(32 <= c < 127 for c in v) and v: return repr(scrub(v).decode())
    if len(v) in (1, 2, 4, 8): return f'{v.hex(" ")} (={int.from_bytes(v, "big")})'
    return v.hex(' ')

def superbinary(b):
    ver, hlen, blen = struct.unpack('>III', b[:12])
    mdo, mdl, pho, phl = struct.unpack('>IIII', b[28:44])
    print(f'  SuperBinary v{ver} hdr={hlen} total={blen} (have {len(b)}) metadata@{mdo}+{mdl} payloadhdrs@{pho}+{phl}')
    for t, v in tlvs(b, mdo, mdo + mdl): print(f'    sbmeta 0x{t:08x}: {show_val(v)}')
    off = pho
    while off < pho + phl:
        phlen, tag = struct.unpack('>I4s', b[off:off + 8])
        pmo, pml, ppo, ppl = struct.unpack('>IIII', b[off + 24:off + 40])
        print(f'  payload {tag.decode()} metadata@{pmo}+{pml} data@{ppo}+{ppl}')
        for t, v in tlvs(b, pmo, pmo + pml): print(f'    meta 0x{t:08x}: {show_val(v)}')
        data = b[ppo:ppo + ppl]
        print(f'    data ({len(data)} bytes): {scrub(data)[:400].hex(" ")}')
        off += phlen

if __name__ == '__main__':
    for path in sys.argv[1:]:
        tags, out = assets(path)
        for aid, blob in sorted(out.items()):
            tag = tags.get(aid, ('?',))[0]
            print(f'== {path.split("/")[-1][:42]} asset {aid} tag={tag} {len(blob)} bytes')
            if tag in ('MTIC', 'HSML') or True:
                try: superbinary(blob)
                except Exception as e: print('  parse error', e, scrub(blob)[:200].hex(' '))
