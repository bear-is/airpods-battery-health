"""Decode MTIC metric payloads using Apple's TMAP schema (from AirPods firmware)."""
import json, struct, sys
sys.path.insert(0, __file__.rsplit('/', 1)[0])
from uarpassets import assets, tlvs

def schemas(*paths):
    out = {}
    for p in paths:
        d = json.load(open(p))
        models = d.get('AppleModelNumbers') or [d['AppleModelNumber']]
        for m in set(models + [d['AppleModelNumber']]):
            for e in d['Events']: out[(m, e['EventID'])] = e
    return out

def decode(event, data):
    off, res = 0, {}
    for f in event['EventFields']:
        n, l, t = f['FieldName'], f['FieldLength'], f['FieldType']
        raw = data[off:off + l]; off += l
        if f.get('FieldPrivacyRestricted'): res[n] = '<private>'; continue
        if t == 'UTF8String': res[n] = raw.split(b'\0')[0].decode('utf8', 'replace')
        elif t in ('UnsignedInteger', 'Integer'): res[n] = int.from_bytes(raw, 'little', signed=(t == 'Integer'))
        else: res[n] = raw.hex()
    return res

def mtic_payloads(path):
    tags, out = assets(path)
    for aid, b in sorted(out.items()):
        if tags.get(aid, ('?',))[0] != 'MTIC' or len(b) < 44: continue
        mdo, mdl, pho, phl = struct.unpack('>IIII', b[28:44]); off = pho
        while off < pho + phl:
            phlen = struct.unpack('>I', b[off:off + 4])[0]
            pmo, pml, ppo, ppl = struct.unpack('>IIII', b[off + 24:off + 40])
            meta = dict(tlvs(b, pmo, pmo + pml))
            yield meta[0x20158200].decode(), int.from_bytes(meta[0x20158201], 'big'), b[ppo:ppo + ppl]
            off += phlen
