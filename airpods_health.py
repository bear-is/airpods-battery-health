#!/usr/bin/env python3
"""AirPods battery health from the Mac's own records.

Whenever AirPods connect to this Mac, macOS's accessory updater (uarpd) pulls
metric packages from them and saves Apple-decoded JSON copies under
/var/db/accessoryupdater/uarpd. That folder is root-only, so this re-runs
itself with sudo. It only reads files.

Usage:  python3 airpods_health.py
"""
import glob, json, os, re, sys
from datetime import datetime

ROOT = '/var/db/accessoryupdater/uarpd/sysdiagnose/assets/metrics'
BUD = ROOT + '/com.apple.Bluetooth.AccessoryBatteryHealthV4Metric/*.log'
CASE = ROOT + '/com.apple.Bluetooth.AccessoryCase.healthV3Metric/*.log'
STAMP = re.compile(r'(\d{4}-\d\d-\d\d-\d\d-\d\d-\d\d)')

def when(path):
    m = STAMP.search(os.path.basename(path))
    return datetime.strptime(m.group(1), '%Y-%m-%d-%H-%M-%S') if m else datetime.min

def latest(pattern, key):
    """Newest record per key(record) -> (time, record)."""
    best = {}
    for path in glob.glob(pattern):
        try: rec = json.load(open(path))
        except (OSError, ValueError): continue
        k, t = key(rec, path), when(path)
        if k not in best or t > best[k][0]: best[k] = (t, rec)
    return best

def best_capacity(rec):
    caps = [rec.get(f'milestone_capacity_mAh_{i}') or 0 for i in range(6)]
    return max(caps + [rec.get('capacity_mAh') or 0])

def main():
    if not os.access(os.path.dirname(ROOT), os.R_OK):
        if os.geteuid() != 0:
            print('Needs admin rights to read the Mac\'s AirPods records.')
            os.execvp('sudo', ['sudo', sys.executable, os.path.abspath(__file__)])
        sys.exit('Cannot read ' + ROOT)

    buds = latest(BUD, lambda r, p: os.path.basename(p).split('-')[0] + ('L' if r.get('bud_side') == 2 else 'R'))
    cases = latest(CASE, lambda r, p: r.get('amn', '?'))
    if not buds and not cases:
        sys.exit('No AirPods health records yet. Connect your AirPods to this Mac, wait a minute, and run again.')

    cols = []  # (title, time, record, is_case)
    for model in sorted({k[:-1] for k in buds}):
        for side, name in (('L', 'Left bud'), ('R', 'Right bud')):
            if model + side in buds: cols.append((name, *buds[model + side], False))
    for amn, (t, r) in sorted(cases.items()): cols.append(('Case', t, r, True))

    def row(label, fn):
        print(f'{label:<22}' + ''.join(f'{fn(r, c):>14}' for _, _, r, c in cols))

    print()
    print(f'{"":<22}' + ''.join(f'{n:>14}' for n, *_ in cols))
    row('Capacity now', lambda r, c: f'{r.get("capacity_mAh")} mAh')
    row('Best recorded', lambda r, c: f'{best_capacity(r)} mAh')
    row('Health (now / best)', lambda r, c: f'{100 * r["capacity_mAh"] / best_capacity(r):.0f}%' if best_capacity(r) else '?')
    row('Charge cycles', lambda r, c: str(r.get('cycle_count')))
    row('Days in use', lambda r, c: str(r.get('time_in_field_days')))
    row('Battery temp max', lambda r, c: f'{r.get("temp_batt_max_C")} C')
    row('Brownouts', lambda r, c: str(r.get('brownout_count')))
    row('Firmware', lambda r, c: str(r.get('sw_version')) if c else '')
    row('Last reading', lambda r, c: next(t for _, t, rr, _ in cols if rr is r).strftime('%b %d %H:%M'))
    print()
    print('Health compares today\'s capacity with the best this battery has recorded, not Apple\'s')
    print('official design figure. Apple replaces batteries below 80%. The case reports a fixed')
    print('capacity, so its health stays at 100%; its cycle count is the useful number.')
    hist = [(n, r) for n, _, r, c in cols if not c]
    if hist:
        print('\nCapacity history (day in use: mAh at cycle count)')
        for n, r in hist:
            pts = [(r.get(f'milestone_time_in_field_timestamp_days_{i}'), r.get(f'milestone_capacity_mAh_{i}'),
                    r.get(f'milestone_cycle_count_at_capacity_{i}')) for i in range(6)]
            print(f'  {n:<10} ' + '   '.join(f'd{d}: {m} mAh @ {cy}' for d, m, cy in pts if m))

if __name__ == '__main__':
    main()
