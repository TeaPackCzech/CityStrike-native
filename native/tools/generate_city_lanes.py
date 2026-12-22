"""Convert user's real Polička street centerlines to a lightweight navigation graph."""
from pathlib import Path
import json, math
root=Path(__file__).resolve().parents[2]
streets=json.loads((root/'analysis/streets.json').read_text())
points=[];edges=set()
def point(p):
    p=tuple(p)
    for i,q in enumerate(points):
        if math.dist(p,q)<0.55:return i
    points.append(p);return len(points)-1
for street in streets:
    g=street['geometry'];lines=[g['coordinates']] if g['type']=='LineString' else g['coordinates']
    for line in lines:
        previous=None
        for a,b in zip(line,line[1:]):
            n=max(1,math.ceil(math.dist(a,b)/5))
            for i in range(n+1):
                t=i/n;p=point((a[0]+(b[0]-a[0])*t,a[1]+(b[1]-a[1])*t))
                if previous is not None and p!=previous:edges.add(tuple(sorted((previous,p))))
                previous=p
for i,p in enumerate(points):
    for j in range(i):
        if math.dist(p,points[j])<4.2:edges.add((j,i))
# GLB source coordinates are x=east, z=-north, y=height above 545 m.
def v(x,y):return [round(x,3),round(-y,3)]
patrol=[v(84.8,144.6),v(86,139),v(88,132),v(91,124),v(82,151)]
raiders=[v(167.3,107.3),v(165.6,112.4),v(162.6,119.7),v(159.5,126),v(173,106)]
relays=[v(103,66.2),v(145,164)]
result={'name':'Polička / Palackého náměstí','points':[v(*p) for p in points],'edges':sorted(edges),'defenders':patrol,'attackers':raiders,'sites':relays,
'attribution':'© ČÚZK, CC BY 4.0 • Ortofoto 2024, DMR 5G, DMP OK, KN, RÚIAN. Original project geometry.'}
(root/'native/data/policka_lanes_survey.json').write_text(json.dumps(result,ensure_ascii=False,indent=2))
print(len(points),'nodes',len(edges),'edges',len(patrol),len(raiders),'spawns')
