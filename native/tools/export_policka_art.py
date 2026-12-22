#!/usr/bin/env python3
"""Transfer the current Polička viewer's original sky, surface maps and distant context.

The detailed context stays visual-only outside the validated gameplay corridor.
The existing city mesh's SMD alpha masks are also preserved in glTF.
"""
import base64
import hashlib
import json
import re
import shutil
import struct
from pathlib import Path

import numpy as np
from export_policka import GLB, MATERIALS, OUT, ROOT, properties

ART = OUT / 'art'


def fix_alpha():
    path = OUT / 'policka_game.glb'
    with path.open('rb') as src:
        magic, version, total, json_size, tag = struct.unpack('<4sIII4s', src.read(20))
        assert magic == b'glTF' and version == 2 and tag == b'JSON'
        doc = json.loads(src.read(json_size))
        changed = []
        for mat in doc['materials']:
            source = MATERIALS / 'citystrike/policka/props' / (mat['name'] + '.vmt')
            if not source.exists():
                continue
            props = properties(source)
            if props.get('$alphatest') != '1':
                continue
            cutoff = float(props['$alphatestreference'])
            if mat.get('alphaMode') != 'MASK' or mat.get('alphaCutoff') != cutoff:
                mat.update(alphaMode='MASK', alphaCutoff=cutoff, doubleSided=props.get('$nocull') == '1')
                changed.append(mat['name'])
        if changed:
            body = json.dumps(doc, separators=(',', ':')).encode()
            body += b' ' * (-len(body) % 4)
            candidate = path.with_suffix('.glb.part')
            with candidate.open('wb') as dst:
                dst.write(struct.pack('<4sIII4s', magic, version, total - json_size + len(body), len(body), tag))
                dst.write(body)
                shutil.copyfileobj(src, dst, 1024*1024)
            candidate.replace(path)
        print('Native foliage alpha masks:', len([m for m in doc['materials'] if m.get('alphaMode')=='MASK']), 'updated', changed, flush=True)
    report_path=ROOT/'native/data/policka_game.json'
    report=json.loads(report_path.read_text())
    with path.open('rb') as src: report['glb_sha256']=hashlib.file_digest(src,'sha256').hexdigest()
    report['alpha_mask_materials']=[m['name'] for m in doc['materials'] if m.get('alphaMode')=='MASK']
    report_path.write_text(json.dumps(report,indent=2))


def context(data):
    glb=GLB()
    photo=(OUT/'policka_0.jpg').read_bytes()
    glb.doc['images'].append({'name':'cuzk_context','mimeType':'image/jpeg','bufferView':glb.append(photo)})
    glb.doc['textures'].append({'source':0,'sampler':0})
    colors={'land':[.79,.77,.73,1], 'roofs':[.79,.77,.73,1], 'walls':[.60,.53,.42,1], 'pond':[.08,.22,.28,1]}
    for key, raw in data['context'].items():
        points=np.asarray(raw,dtype=np.float32)
        assert points.shape[1]==5 and len(points)%3==0
        pos=points[:,:3].reshape(-1,3,3)
        n=np.cross(pos[:,1]-pos[:,0],pos[:,2]-pos[:,0])
        norm=np.linalg.norm(n,axis=1)
        ok=norm>1e-6
        normals=np.repeat(n[ok]/norm[ok,None],3,axis=0)
        info={'name':'context_'+key,'doubleSided':True,'pbrMetallicRoughness':{'baseColorFactor':colors[key],'roughnessFactor':.92,'metallicFactor':0}}
        if key in ['land','roofs']:info['pbrMetallicRoughness']['baseColorTexture']={'index':0}
        glb.doc['materials'].append(info)
        glb.mats[key]=(len(glb.doc['materials'])-1,np.ones(2),(1,1))
        vertices=points.reshape(-1,3,5)[ok].reshape(-1,5)
        glb.mesh('Context_'+key,{key:[np.column_stack((vertices[:,:3],normals,vertices[:,3:5]))]})
    glb.write(OUT/'policka_context.glb')
    return glb.triangles


def run():
    fix_alpha()
    html=ROOT/'build/Policka.html'
    payload=html.read_bytes()
    match=re.search(rb'<script id="citydata" type="application/json">(.*?)</script>',payload,re.S)
    assert match
    city=json.loads(match[1])
    ART.mkdir(exist_ok=True)
    names=['horizon.hdr','reflections.hdr','town/leafy_grass.webp','town/aerial_grass_rock.webp','town/asphalt_06.webp','town/square_concrete_pavers.webp','mask.png']
    proof={}
    for name in names:
        raw=base64.b64decode(city['images'][name])
        dest=ART/Path(name).name
        dest.write_bytes(raw)
        proof[dest.name]=hashlib.sha256(raw).hexdigest()
    count=context(city['data'])
    with (OUT/'policka_context.glb').open('rb') as stream:sha=hashlib.file_digest(stream,'sha256').hexdigest()
    record={'html_sha256':hashlib.sha256(payload).hexdigest(),'images':proof,'context_triangles':count,'context_sha256':sha}
    (ROOT/'native/data/policka_art.json').write_text(json.dumps(record,indent=2))
    print(record,flush=True)


if __name__=='__main__':run()
