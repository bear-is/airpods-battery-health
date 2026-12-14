"""Group MTIC metric payloads by (model, metric id, bud marker) across captures; show which bytes change."""
import struct, sys, collections
sys.path.insert(0, sys.argv[0].rsplit('/', 1)[0])
from uarpassets import assets, tlvs

def mtic(path):
    tags, out = assets(path)
    for aid, b in out.items():
        if tags.get(aid, ('?',))[0] != 'MTIC' or len(b) < 44: continue
        mdo, mdl, pho, phl = struct.unpack('>IIII', b[28:44])
        sb = dict(tlvs(b, mdo, mdo + mdl))
        off = pho
        while off < pho + phl:
            phlen = struct.unpack('>I', b[off:off+4])[0]
            pmo, pml, ppo, ppl = struct.unpack('>IIII', b[off + 24:off + 40])
            meta = dict(tlvs(b, pmo, pmo + pml))
            yield sb, meta, b[ppo:ppo + ppl]
            off += phlen

groups = collections.defaultdict(list)
for path in sys.argv[1:]:
    when = path.split('uarpd-')[-1][11:19]
    for sb, meta, data in mtic(path):
        model = (meta.get(0x20158200) or sb.get(0x20158200) or b'?').decode('latin1')
        mid = (meta.get(0x20158201) or sb.get(0x20158201) or b'????').hex()
        bud = data[53:57].hex() if len(data) > 57 else '?'
        groups[(model, mid, bud)].append((when, data))

for k in sorted(groups):
    rows = groups[k]
    print(f'== model {k[0]} metric 0x{k[1]} marker {k[2]}: {len(rows)} samples, lens {[len(d) for _, d in rows]}')
    if len(rows) < 2: continue
    base = rows[0][1]
    for when, d in rows[1:]:
        diffs = [i for i in range(min(len(base), len(d))) if base[i] != d[i]]
        print(f'   {rows[0][0]} vs {when}: {len(diffs)} bytes differ at {[i-78 for i in diffs][:40]} (offsets from byte 78)')
