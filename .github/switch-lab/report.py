# Temporary. Counts back-and-forth jumps: two moves of 2pt or more in opposite directions, frame after frame.
import csv
for v in ['new', 'edge', 'newgrid']:
    try:
        rows = list(csv.reader(open(f'/tmp/lab/trace-{v}.csv')))
    except FileNotFoundError:
        print(v, 'no trace'); continue
    out = [f'{v}: {len(rows)} frames']
    for col, name in [(1, 'switch'), (2, 'search'), (3, 'offset'), (4, 'inset')]:
        vals = [float(r[col]) for r in rows if r[col]]
        d = [b - a for a, b in zip(vals, vals[1:])]
        flips = [i for i in range(1, len(d)) if d[i] * d[i-1] < 0 and abs(d[i]) >= 2 and abs(d[i-1]) >= 2]
        out.append(f'{name} jumps={len(flips)} range={min(vals, default=0):.0f}..{max(vals, default=0):.0f}')
    print(' | '.join(out))
    vals = [float(r[1]) for r in rows if r[1]]
    changes = [vals[0]] if vals else []
    for x in vals:
        if abs(x - changes[-1]) >= 1: changes.append(x)
    print(v, 'switch path:', ' '.join(f'{x:.0f}' for x in changes[:400]))
