#!/usr/bin/env python3
"""Keep the verified Hammer solids and walkable surfaces above the render terrain."""
from collections import defaultdict
from pathlib import Path
import hashlib
import json
from export_policka import GLB, brush_geometry
from check_vmf import field, parse
from policka_water_boundary import rings
import numpy as np

root = Path(__file__).resolve().parents[2]
source = root/'build/policka_css.vmf'
report = json.loads((root/'qa/production.json').read_text())
raw = source.read_bytes()
assert hashlib.sha256(raw).hexdigest() == report['sha256']
vmf = parse(raw.decode('ascii'))
entities = [n for k,n,_ in vmf if k in ('entity','world')]
detail = [n for n in entities if field(n,'classname') == 'func_detail']
groups = list(report['collision_groups'].items())
assert len(groups) == len(detail)

class BrushMaterialDimensions:
    # Texture coordinates are irrelevant to a physics shape.
    def material(self, name):
        return 0, (1,1), (1,1)

material = BrushMaterialDimensions()
solids = defaultdict(list)
walkways = defaultdict(list)
world = next(n for n in entities if field(n, 'classname') == 'worldspawn')
brush_geometry(material, world, None, defaultdict(list), solids)
for entry, (name, expected) in zip(detail, groups):
    assert sum(k == 'solid' for k,_,_ in entry) == expected, name
    # The render scene's original detailed terrain replaces these coarse prisms.
    if name == 'relief':
        continue
    is_walkway = name in ('pond','park','paving')
    brush_geometry(material, entry, walkways if is_walkway else None, defaultdict(list), solids)
result = GLB()
result.mesh('COLLISION_GROUND',walkways)
result.mesh('COLLISION_SOLID',solids)
# Player-only ribbon along the surveyed waterline. Keep the boardwalk clear.
water=[]
for ring in rings():
    for a,b in zip(ring,ring[1:]):
        lo_a=np.array([a[0],-5,-a[1]])
        lo_b=np.array([b[0],-5,-b[1]])
        hi_a=lo_a+np.array([0,35,0]);hi_b=lo_b+np.array([0,35,0])
        vertices=np.array([lo_a,lo_b,hi_b,lo_a,hi_b,hi_a])
        normal=np.cross(lo_b-lo_a,hi_b-lo_a)
        if np.linalg.norm(normal)<1e-8:continue
        normal/=np.linalg.norm(normal)
        water.append(np.column_stack((vertices,np.tile(normal,(6,1)),np.zeros((6,2)))))
result.mesh('COLLISION_PLAYER_WATER',{'collision':water})
result.write(root/'native/maps/policka_collision.glb')
print('Collision meshes:', len(result.doc['nodes']), 'triangles:', result.triangles)
