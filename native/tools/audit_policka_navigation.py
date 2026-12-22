#!/usr/bin/env python3
"""Check the exact native surface and original VMF solid volumes in metres.

The expanded convex planes are conservative capsule clearance checks. The
runtime physics audit separately tests Godot's actual triangle collisions.
"""
from collections import defaultdict, Counter, deque
from pathlib import Path
import argparse
import json
import math
import struct
import sys
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'scripts'))
from check_vmf import PLANE, parse, field, face, unit, cross, sub, dot
from policka_water_boundary import water_region
from shapely.geometry import Point
from shapely.prepared import prep

METERS = .0254
CELL = 5.0
RADIUS = .34
HEIGHT = 1.82
FLOOR_GAP = .075


def native(points):
    return np.asarray(points,dtype=np.float64)[...,[0,2,1]]*[1,1,-1]


def mesh_triangles(path,node_name):
    with path.open('rb') as f:
        magic,version,_,size,tag=struct.unpack('<4sIII4s',f.read(20))
        assert (magic,version,tag)==(b'glTF',2,b'JSON')
        doc=json.loads(f.read(size));data_start=28+size
        def array(index):
            info=doc['accessors'][index];view=doc['bufferViews'][info['bufferView']]
            dtype={5126:'<f4',5125:'<u4',5123:'<u2',5121:'u1'}[info['componentType']]
            dim={'SCALAR':1,'VEC3':3}[info['type']]
            f.seek(data_start+view.get('byteOffset',0)+info.get('byteOffset',0))
            return np.frombuffer(f.read(info['count']*np.dtype(dtype).itemsize*dim),dtype=dtype).reshape(-1,dim)
        node=next(i for i in doc['nodes'] if i['name']==node_name)
        assert not node.get('matrix'), 'Collision terrain must use world metre coordinates'
        meshes=[]
        for p in doc['meshes'][node['mesh']]['primitives']:
            vertices=array(p['attributes']['POSITION'])
            indices=array(p['indices']).ravel() if 'indices' in p else np.arange(len(vertices))
            meshes.append(vertices[indices].reshape(-1,3,3))
        return np.concatenate(meshes).astype(np.float64)


def cells(lo,hi):
    return ((x,z) for x in range(math.floor(lo[0]/CELL),math.floor(hi[0]/CELL)+1)
                  for z in range(math.floor(lo[1]/CELL),math.floor(hi[1]/CELL)+1))


class Ground:
    def __init__(self):
        self.tri=np.concatenate([mesh_triangles(ROOT/'native/maps/render/policka_render.glb','ART_mesh_0'),
                                mesh_triangles(ROOT/'native/maps/policka_collision.glb','COLLISION_GROUND')])
        a=self.tri[:,0];e=self.tri[:,1]-a;f=self.tri[:,2]-a
        det=e[:,0]*f[:,2]-e[:,2]*f[:,0]
        ok=np.abs(det)>1e-10
        self.tri=self.tri[ok];self.a=a[ok];self.e=e[ok];self.f=f[ok];self.det=det[ok]
        self.index=defaultdict(list)
        xy=self.tri[:,:,[0,2]]
        for i,(lo,hi) in enumerate(zip(xy.min(axis=1),xy.max(axis=1))):
            for k in cells(lo,hi):self.index[k].append(i)
        self.index={k:np.asarray(v,dtype=np.int32) for k,v in self.index.items()}

    def height(self,x,z):
        ids=self.index.get((math.floor(x/CELL),math.floor(z/CELL)))
        if ids is None:return None
        a=self.a[ids];e=self.e[ids];f=self.f[ids];d=self.det[ids]
        dx=x-a[:,0];dz=z-a[:,2]
        u=(dx*f[:,2]-dz*f[:,0])/d;v=(dz*e[:,0]-dx*e[:,2])/d
        ok=(u>=-1e-5)&(v>=-1e-5)&(u+v<=1.00001)
        if not ok.any():return None
        y=a[:,1]+u*e[:,1]+v*f[:,1]
        return float(y[ok].max())


class SolidIndex:
    def __init__(self):
        doc=parse((ROOT/'build/policka_css.vmf').read_text())
        production=json.loads((ROOT/'qa/production.json').read_text())
        entity=[n for k,n,_ in doc if k in ('entity','world')]
        details=[n for n in entity if field(n,'classname')=='func_detail']
        groups=list(production['collision_groups'])
        world=next(n for n in entity if field(n,'classname')=='worldspawn')
        self.index=defaultdict(list)
        self.solids=[]
        for name,group in [('world',world),*zip(groups,details)]:
            if name=='relief':continue
            for key,brush,_ in group:
                if key!='solid':continue
                sides=[v for k,v,_ in brush if k=='side']
                materials=[field(s,'material') for s in sides]
                if any('toolsskybox' in m for m in materials) and not any('toolsplayerclip' in m for m in materials):continue
                planes=[]
                for side in sides:
                    vals=tuple(map(float,PLANE.fullmatch(field(side,'plane')).groups()))
                    a,b,c=vals[:3],vals[3:6],vals[6:]
                    n=unit(cross(sub(a,b),sub(c,b)))
                    planes.append((n,dot(n,b),None))
                vertices=[v for i,(n,d,_) in enumerate(planes) for v in face(n,d,planes,i)]
                if not vertices:continue
                p=native(vertices)*METERS;n=native([v[0] for v in planes]);d=np.array([v[1] for v in planes])*METERS
                lo=p.min(axis=0);hi=p.max(axis=0)
                idx=len(self.solids);self.solids.append((name,field(brush,'id'),n,d,lo,hi))
                for cell in cells(lo[[0,2]]-RADIUS,hi[[0,2]]+RADIUS):self.index[cell].append(idx)

    def hit(self,x,y,z,radius=RADIUS):
        for idx in self.index.get((math.floor(x/CELL),math.floor(z/CELL)),[]):
            name,id,n,d,lo,hi=self.solids[idx]
            if x<lo[0]-radius or x>hi[0]+radius or z<lo[2]-radius or z>hi[2]+radius:continue
            if y+HEIGHT<lo[1] or y>hi[1]:continue
            # The vertical line of the capsule centre is intersected with the
            # convex brush expanded by the same radius as the character.
            q=d+radius-n[:,0]*x-n[:,2]*z
            vertical=n[:,1];flat=abs(vertical)<1e-8
            if (q[flat]<-1e-6).any():continue
            upper=vertical>1e-8; lower=vertical< -1e-8
            top=min(hi[1]+radius,float(np.min(q[upper]/vertical[upper])) if upper.any() else math.inf)
            bottom=max(lo[1]-radius,float(np.max(q[lower]/vertical[lower])) if lower.any() else -math.inf)
            if bottom<=top and y+HEIGHT-radius>=bottom and y+radius<=top:
                return (name,id)
        return None


class Audit:
    def __init__(self):
        self.ground=Ground();self.solid=SolidIndex()
        self.cache={}
        self.water=prep(water_region().buffer(RADIUS))

    def sample(self,x,z):
        key=(round(x,4),round(z,4))
        if key in self.cache:return self.cache[key]
        y=self.ground.height(x,z)
        hit=None
        if self.water.covers(Point(x,-z)):
            hit=("water_boundary","pond")
        elif y is not None:
            hit=self.solid.hit(x,y+FLOOR_GAP,z)
        result=(y,hit)
        self.cache[key]=result
        return result

    def edge(self,a,b):
        length=math.dist(a,b);n=max(1,math.ceil(length/.25));prev=None
        for i in range(n+1):
            t=i/n;x=a[0]+(b[0]-a[0])*t;z=a[1]+(b[1]-a[1])*t
            h,hit=self.sample(x,z)
            if h is None:return {'reason':'no_ground','at':[x,z]}
            if hit:return {'reason':'solid','at':[x,h,z],'solid':hit}
            if prev is not None and abs(h-prev)>max(.26,length/n*math.tan(math.radians(48))):
                return {'reason':'height_step','at':[x,h,z],'step':round(h-prev,4)}
            prev=h
        return None


def main():
    p=argparse.ArgumentParser();p.add_argument('--output',default=str(ROOT/'qa/policka_navigation_audit.json'));args=p.parse_args()
    lanes=json.loads((ROOT/'native/data/policka_lanes.json').read_text())
    audit=Audit();points=lanes['points'];bad_points={};bad_edges=[]
    for i,(x,z) in enumerate(points):
        h,hit=audit.sample(x,z)
        if h is None or hit:bad_points[i]={'at':[x,h,z],'solid':hit,'missing_ground':h is None}
    for a,b in lanes['edges']:
        issue=audit.edge(points[a],points[b])
        if issue:bad_edges.append({'edge':[a,b],**issue})
    endpoints={}
    for label in ('defenders','attackers','sites'):
        endpoints[label]=[{'point':p,'height':audit.sample(*p)[0],'solid':audit.sample(*p)[1]} for p in lanes[label]]
    adjacency=defaultdict(list);bad_set={tuple(e['edge']) for e in bad_edges}
    for a,b in lanes['edges']:
        if (a,b) not in bad_set and a not in bad_points and b not in bad_points:adjacency[a].append(b);adjacency[b].append(a)
    left=set(range(len(points)))-set(bad_points);components=[]
    while left:
        todo=[left.pop()];out=[]
        while todo:
            a=todo.pop();out.append(a)
            for b in adjacency[a]:
                if b in left:left.remove(b);todo.append(b)
        components.append(sorted(out))
    components.sort(key=len,reverse=True)
    report={'points':len(points),'edges':len(lanes['edges']),'ground_triangles':len(audit.ground.tri),'solid_brushes':len(audit.solid.solids),
            'bad_points':bad_points,'bad_edges':bad_edges,'endpoints':endpoints,'valid_components':components,'sampled_positions':len(audit.cache)}
    Path(args.output).write_text(json.dumps(report,indent=2,ensure_ascii=False))
    print('Navigation points:',len(points),'blocked/missing:',len(bad_points),'edges:',len(lanes['edges']),'issues:',Counter(e['reason'] for e in bad_edges),'clear components:',[len(c) for c in components],'samples:',len(audit.cache),flush=True)
    print('Endpoint clearance:',endpoints,flush=True)
    for e in bad_edges[:25]:print(e,flush=True)

if __name__=='__main__':main()
