#!/usr/bin/env python3
"""Repartition exact transform records into GPU batches, preserving all instances."""
import base64
import math
import sys
import json
from collections import defaultdict
from pathlib import Path
import numpy as np

root = Path(__file__).resolve().parents[2]
path = root/'native/data/policka_render.json'
source = Path(sys.argv[1]) if len(sys.argv)>1 else path
report = json.loads(source.read_text())
records = {r['name']: r for r in report['records']}
old = report['instances']
by_base = defaultdict(list)
for batch in old:
    transforms = np.frombuffer(base64.b64decode(batch['buffer']),dtype='<f4').reshape(-1,16).copy()
    if 'origin' in batch:
        transforms[:, [3,7,11]] += np.asarray(batch['origin'],dtype='<f4')
    by_base[batch['base']].append(transforms)
packed = []
for base, matrices in by_base.items():
    info = records[base]
    data = np.concatenate(matrices)
    cells = defaultdict(list)
    # The source contains thousands of tiny alpha-mask blades. Their groups are
    # kept local; larger groups elsewhere reduce command overhead on the GPU.
    if 'jemná stébla' in info['source']:
        size = 24
    elif info['parent'].startswith('Grass'):
        size = 128
    elif info['parent'] == 'Shrubs_Park':
        size = 128
    else:
        size = 384
    for i, transform in enumerate(data):
        cell = math.floor(transform[3]/size),math.floor(transform[11]/size)
        cells[cell].append(i)
    for (x,z), ids in cells.items():
        rows = data[ids].copy()
        origin = np.round(rows[:,[3,7,11]].mean(axis=0)).astype('<f4')
        rows[:,[3,7,11]] -= origin
        packed.append({'base':base, 'cell':f'{x},{z}', 'count':len(rows),
                       'origin':origin.tolist(), 'buffer':base64.b64encode(rows.tobytes()).decode()})
assert sum(b['count'] for b in old) == sum(b['count'] for b in packed)
report['instances'] = packed
path.write_text(json.dumps(report,separators=(',',':'),ensure_ascii=False))
print('GPU batches:',len(old),'->',len(packed), 'instances:',sum(b['count'] for b in packed))
