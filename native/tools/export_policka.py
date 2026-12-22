#!/usr/bin/env python3
"""Convert the released CityStrike Polička VMF/SMD/VMT assets to native glTF.

The Source files are the project's own authored game geometry. Visual meshes
retain model groups, material UVs and per-prop fades; brush collision remains
independent of decorative geometry. No Source game runtime is required.
"""
import hashlib
import io
import json
import re
import struct
import sys
from collections import defaultdict
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'scripts'))
from check_vmf import PLANE, parse, field, face, unit, cross, sub, dot

SOURCE = ROOT / 'build'
MATERIALS = SOURCE / 'cstrike/materials'
OUT = ROOT / 'native/maps'
HU = 0.0254


def native(points):
    return np.asarray(points, dtype=np.float32)[..., [0, 2, 1]] * [1, 1, -1]


def properties(path):
    return {k.lower(): v for k, v in re.findall(r'"(\$[a-zA-Z0-9_]+)"\s*"([^"]+)"', path.read_text())}


def image_from_vtf(path):
    with path.open('rb') as stream:
        header = stream.read(80)
        assert header[:4] == b'VTF\0', path
        w, h = struct.unpack_from('<HH', header, 16)
        fmt = struct.unpack_from('<I', header, 52)[0]
        assert fmt in (2, 0), (path, fmt)
        channels = 3 if fmt == 2 else 4
        stream.seek(-w * h * channels, 2)
        return Image.frombytes('RGB' if channels == 3 else 'RGBA', (w, h), stream.read())


class GLB:
    def __init__(self):
        self.doc = {'asset': {'version': '2.0', 'generator': 'CityStrike native map exporter', 'copyright': '© ČÚZK, CC BY 4.0; CityStrike original city assets'},
                    'scene': 0, 'scenes': [{'nodes': []}], 'nodes': [], 'meshes': [], 'materials': [],
                    'bufferViews': [], 'accessors': [], 'textures': [], 'images': [],
                    'samplers': [{'wrapS': 10497, 'wrapT': 10497, 'magFilter': 9729, 'minFilter': 9987}]}
        self.buffer = bytearray()
        self.mats = {}
        self.tex = {}
        self.triangles = 0

    def append(self, data, target=None):
        view = {'buffer': 0, 'byteOffset': len(self.buffer), 'byteLength': len(data)}
        if target:
            view['target'] = target
        self.doc['bufferViews'].append(view)
        self.buffer.extend(data)
        self.buffer.extend(b'\0' * (-len(self.buffer) % 4))
        return len(self.doc['bufferViews']) - 1

    def accessor(self, data, position=False):
        data = np.ascontiguousarray(data, dtype='<f4')
        assert np.isfinite(data).all()
        result = {'bufferView': self.append(data.tobytes(), 34962), 'componentType': 5126,
                  'count': len(data), 'type': f'VEC{data.shape[1]}'}
        if position:
            result.update(min=data.min(axis=0).tolist(), max=data.max(axis=0).tolist())
        self.doc['accessors'].append(result)
        return len(self.doc['accessors']) - 1

    def texture(self, name, normal=False):
        if name in self.tex:
            return self.tex[name]
        img = image_from_vtf(MATERIALS / (name + '.vtf'))
        stream = io.BytesIO()
        if normal or img.mode == 'RGBA':
            img.save(stream, 'PNG', compress_level=3)
            mime = 'image/png'
        else:
            img.save(stream, 'JPEG', quality=94 if img.width >= 512 else 100, subsampling=0)
            mime = 'image/jpeg'
        index = len(self.doc['images'])
        self.doc['images'].append({'name': name.replace('/', '_'), 'mimeType': mime, 'bufferView': self.append(stream.getvalue())})
        self.doc['textures'].append({'source': index, 'sampler': 0})
        self.tex[name] = index
        return index

    def material(self, name):
        if name in self.mats:
            return self.mats[name]
        if name == 'collision':
            info = {'name': name, 'pbrMetallicRoughness': {'baseColorFactor': [0, 0, 0, 1]}}
            scale = np.ones(2)
            dims = (1, 1)
        else:
            props = properties(MATERIALS / (name + '.vmt'))
            color = np.array([float(v) for v in props.get('$color2', props.get('$color', '[1 1 1]')).strip('[]').split()])
            color = np.where(color <= .04045, color / 12.92, ((color + .055) / 1.055) ** 2.4)
            base = props['$basetexture']
            with (MATERIALS / (base + '.vtf')).open('rb') as f:
                dims = struct.unpack_from('<HH', f.read(20), 16)
            reflective = '$envmap' in props
            pbr = {'baseColorTexture': {'index': self.texture(base)}, 'baseColorFactor': [*color.tolist(), 1],
                   'roughnessFactor': .36 if reflective else .88, 'metallicFactor': .20 if reflective else 0}
            info = {'name': name.rsplit('/', 1)[-1], 'pbrMetallicRoughness': pbr,
                    'doubleSided': props.get('$nocull') == '1'}
            if props.get('$alphatest') == '1':
                info.update(alphaMode='MASK', alphaCutoff=float(props.get('$alphatestreference', '.5')))
            if '$bumpmap' in props:
                info['normalTexture'] = {'index': self.texture(props['$bumpmap'], True)}
            transform = re.search(r'scale\s+([-\d.]+)\s+([-\d.]+)', props.get('$basetexturetransform', ''))
            scale = np.array([float(v) for v in transform.groups()]) if transform else np.ones(2)
        self.doc['materials'].append(info)
        result = (len(self.doc['materials']) - 1, scale, dims)
        self.mats[name] = result
        return result

    def mesh(self, name, batches):
        primitives = []
        for mat, groups in batches.items():
            data = np.concatenate(groups, axis=0)
            if not len(data):
                continue
            material, scale, _ = self.material(mat)
            uv = data[:, 6:8] * scale
            attributes = {'POSITION': self.accessor(data[:, :3], True), 'NORMAL': self.accessor(data[:, 3:6]),
                          'TEXCOORD_0': self.accessor(uv)}
            primitives.append({'attributes': attributes, 'material': material, 'mode': 4})
            self.triangles += len(data) // 3
        if not primitives:
            return
        self.doc['meshes'].append({'name': name, 'primitives': primitives})
        self.doc['nodes'].append({'name': name, 'mesh': len(self.doc['meshes']) - 1})
        self.doc['scenes'][0]['nodes'].append(len(self.doc['nodes']) - 1)

    def write(self, path):
        self.doc['buffers'] = [{'byteLength': len(self.buffer)}]
        body = json.dumps(self.doc, separators=(',', ':')).encode()
        body += b' ' * (-len(body) % 4)
        tmp = path.with_suffix('.glb.part')
        with tmp.open('wb') as out:
            out.write(struct.pack('<4sIII4s', b'glTF', 2, 28 + len(body) + len(self.buffer), len(body), b'JSON'))
            out.write(body)
            out.write(struct.pack('<I4s', len(self.buffer), b'BIN\0'))
            out.write(self.buffer)
        tmp.replace(path)


def axes(side, name):
    txt = field(side, name)
    m = re.fullmatch(r'\[([^]]+)\]\s+([-\d.]+)', txt)
    assert m, txt
    vals = np.array([float(n) for n in m.group(1).split()])
    return vals[:3], vals[3], float(m.group(2))


def brush_geometry(glb, entity, ground, visual, collider):
    for key, solid, _ in entity:
        if key != 'solid':
            continue
        sides = [v for k, v, _ in solid if k == 'side']
        planes = []
        for side in sides:
            vals = tuple(map(float, PLANE.fullmatch(field(side, 'plane')).groups()))
            a, b, c = vals[:3], vals[3:6], vals[6:]
            n = unit(cross(sub(a, b), sub(c, b)))
            planes.append((n, dot(n, b), None))
        materials = [field(s, 'material') for s in sides]
        if any('toolsskybox' in m for m in materials) and not any('toolsplayerclip' in m for m in materials):
            continue
        for i, (n, d, _) in enumerate(planes):
            poly = face(n, d, planes, i)
            triangles = np.array([v for j in range(1, len(poly)-1) for v in (poly[0], poly[j], poly[j+1])], dtype=np.float64)
            if not len(triangles):
                continue
            p = native(triangles) * HU
            normal = np.broadcast_to(native(n), p.shape)
            data = np.column_stack((p, normal, np.zeros((len(p), 2))))
            if ground is not None and n[2] > .35:
                ground['collision'].append(data)
            else:
                collider['collision'].append(data)
            mat = materials[i]
            if mat.startswith('tools/'):
                continue
            _, _, (w, h) = glb.material(mat)
            for k, (side_axis, size) in enumerate((('uaxis', w), ('vaxis', h))):
                direction, offset, scale = axes(sides[i], side_axis)
                data[:, 6+k] = (triangles @ direction / scale + offset) / size
            visual[mat].append(data)


def prop_geometry(glb, name, anchor):
    path = SOURCE / 'models_src' / (name + '.smd')
    raw = path.read_text().split('triangles\n', 1)[1].splitlines()
    assert raw[-1] == 'end' and (len(raw)-1) % 4 == 0, path
    mats = np.array(raw[:-1:4])
    rows = (line for i, line in enumerate(raw[:-1]) if i % 4 != 0)
    vals = np.fromstring(' '.join(rows), sep=' ', dtype=np.float32).reshape(-1, 3, 9)
    assert len(vals) == len(mats) and not np.any(vals[:, :, 0]), path
    # SMD locales are rotated −90° about the Z axis; undo this before Y-up conversion.
    smd_pos = vals[:, :, 1:4]
    smd_norm = vals[:, :, 4:7]
    position = np.stack((-smd_pos[..., 1], smd_pos[..., 2], -smd_pos[..., 0]), axis=-1) * HU + native(anchor) * HU
    normal = np.stack((-smd_norm[..., 1], smd_norm[..., 2], -smd_norm[..., 0]), axis=-1)
    uv = vals[:, :, 7:9].copy()
    uv[..., 1] = 1 - uv[..., 1]
    data = np.concatenate((position, normal, uv), axis=-1)
    glb.mesh(name, {'citystrike/policka/props/' + mat: [data[mats == mat].reshape(-1, 8)] for mat in np.unique(mats)})
    return len(vals)


def run():
    vmf = SOURCE / 'policka_css.vmf'
    vmf_bytes = vmf.read_bytes()
    report = json.loads((ROOT / 'qa/production.json').read_text())
    digest = hashlib.sha256(vmf_bytes).hexdigest()
    assert digest == report['sha256'], 'Map sources changed; wait for the next consistent release.'
    root = parse(vmf_bytes.decode('ascii'))
    glb = GLB()
    ground = defaultdict(list)
    solid_colliders = defaultdict(list)
    terrain_colliders = defaultdict(list)
    entities = [n for k, n, _ in root if k in ('entity', 'world')]
    detail = [n for n in entities if field(n, 'classname') == 'func_detail']
    groups = list(report['collision_groups'].items())
    assert len(detail) == len(groups), (len(detail), len(groups))
    world = next(n for n in entities if field(n, 'classname') == 'worldspawn')
    visible = defaultdict(list)
    brush_geometry(glb, world, None, visible, solid_colliders)
    glb.mesh('World_boundary', visible)
    for entry, (name, expected) in zip(detail, groups):
        assert sum(k == 'solid' for k, _, _ in entry) == expected, name
        visible = defaultdict(list)
        is_ground = name in ('relief', 'pond', 'park', 'paving')
        # Terrain and the walkable water/deck surfaces also supply spawn raycasts.
        brush_geometry(glb, entry, ground if is_ground else None, visible, terrain_colliders if name == 'relief' else solid_colliders)
        glb.mesh('Brush_' + name, visible)
    glb.mesh('COLLISION_GROUND', ground)
    glb.mesh('COLLISION_SOLID', solid_colliders)
    glb.mesh('COLLISION_TERRAIN', terrain_colliders)
    props = [n for n in entities if field(n, 'classname') == 'prop_static']
    active = {Path(x).stem for x in (SOURCE / 'models_src/aktivni.txt').read_text().splitlines()}
    actual = {Path(field(n, 'model')).stem for n in props}
    assert actual == active and len(props) == report['models']
    fades = {}
    count = 0
    for i, prop in enumerate(props, 1):
        name = Path(field(prop, 'model')).stem
        assert field(prop, 'angles') == '0 0 0', name
        anchor = np.array([float(v) for v in field(prop, 'origin').split()])
        count += prop_geometry(glb, name, anchor)
        end = field(prop, 'fademaxdist')
        if end and float(end) > 0:
            fades[name] = {'begin': float(field(prop, 'fademindist') or end) * HU, 'end': float(end) * HU}
        if i % 50 == 0:
            print(f'Imported {i}/{len(props)} props; {count:,} triangles', flush=True)
    path = OUT / 'policka_game.glb'
    glb.write(path)
    texture = image_from_vtf(MATERIALS / 'citystrike/policka/streets_detail.vtf')
    texture.save(OUT / 'streets_detail.jpg', quality=93, subsampling=0)
    proof = {'source_sha256': digest, 'models': len(props), 'prop_triangles': count, 'brushes': report['brushes'],
             'total_triangles': glb.triangles, 'meshes': len(glb.doc['meshes']), 'materials': len(glb.mats), 'fades': fades,
             'glb_sha256': hashlib.file_digest(path.open('rb'), 'sha256').hexdigest()}
    (ROOT / 'native/data/policka_game.json').write_text(json.dumps(proof, indent=2))
    print({k: v for k, v in proof.items() if k != 'fades'}, flush=True)


if __name__ == '__main__':
    run()
