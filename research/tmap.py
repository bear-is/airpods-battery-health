"""Unarchive TMAP (NSKeyedArchiver plist) from AirPods firmware into plain JSON."""
import plistlib, sys, json
def load(path):
    p = plistlib.load(open(path, 'rb')); objs = p['$objects']
    def r(x, depth=0):
        if isinstance(x, plistlib.UID): x = objs[x.data]
        if isinstance(x, dict):
            if 'NS.keys' in x: return {str(r(k)): r(v) for k, v in zip(x['NS.keys'], x['NS.objects'])}
            if 'NS.objects' in x: return [r(v) for v in x['NS.objects']]
            if 'NS.string' in x: return x['NS.string']
            return {k: r(v) for k, v in x.items() if k != '$class'}
        if isinstance(x, list): return [r(v) for v in x]
        if isinstance(x, bytes): return x.hex()
        return x
    return r(p['$top']['root'])
if __name__ == '__main__':
    d = load(sys.argv[1]); json.dump(d, open(sys.argv[2], 'w'), indent=1, default=str)
    print({k: (v if not isinstance(v, list) else f'{len(v)} items') for k, v in d.items()})
