#!/usr/bin/env python3
"""Build a clearance-audited connected graph from surveyed streets and open space.

Original street nodes remain in the graph wherever the player capsule can reach
both the exact terrain and its neighbours. Additional nodes cover traversable
open terrain, courtyards, alleys and the park without shortcutting through walls.
"""
from collections import defaultdict, Counter, deque
from pathlib import Path
import heapq
import json
import math
import argparse
import numpy as np
from audit_policka_navigation import Audit, ROOT

SPACING=2.5
EXCLUDED_PHYSICS_EDGES={tuple(sorted(((-30.0,80.0),(-30.0,82.5))))}


def inside(point, polygon):
    x,z=point
    return all((b[0]-a[0])*(z-a[1])-(b[1]-a[1])*(x-a[0])>=-1e-6 for a,b in zip(polygon,polygon[1:]+polygon[:1]))


def connected(count,edges):
    neighbours=defaultdict(list)
    for a,b in edges:neighbours[a].append(b);neighbours[b].append(a)
    left=set(range(count));groups=[]
    while left:
        todo=[left.pop()];out=[]
        while todo:
            index=todo.pop();out.append(index)
            for nxt in neighbours[index]:
                if nxt in left:left.remove(nxt);todo.append(nxt)
        groups.append(out)
    return sorted(groups,key=len,reverse=True)


def fine_route(a,b,audit,polygon):
    """Try a finer local path when regular sampling misses a narrow entrance."""
    step=.5
    margin=5.0
    low=[math.floor((min(a[i],b[i])-margin)/step) for i in range(2)]
    high=[math.ceil((max(a[i],b[i])+margin)/step) for i in range(2)]
    def position(key):return (key[0]*step,key[1]*step)
    def walkable(key):
        if any(key[i]<low[i] or key[i]>high[i] for i in range(2)):return False
        point=position(key)
        if not inside(point,polygon):return False
        h,hit=audit.sample(*point)
        return h is not None and hit is None
    def anchors(point):
        base=[round(x/step) for x in point]
        return [(base[0]+x,base[1]+z) for x in range(-2,3) for z in range(-2,3)
                if walkable((base[0]+x,base[1]+z)) and audit.edge(point,position((base[0]+x,base[1]+z))) is None]
    starts=anchors(a);goals=set(anchors(b))
    if not starts or not goals:return None
    queue=[];cost={};parent={}
    for key in starts:
        distance=math.dist(a,position(key));cost[key]=distance;parent[key]=None
        heapq.heappush(queue,(distance+math.dist(position(key),b),distance,key))
    while queue:
        _,distance,key=heapq.heappop(queue)
        if distance!=cost[key]:continue
        if key in goals:
            chain=[b];node=key
            while node is not None:chain.append(position(node));node=parent[node]
            chain.append(a);chain.reverse()
            simplified=[chain[0]];index=0
            while index<len(chain)-1:
                far=index+1
                for next_index in range(index+2,len(chain)):
                    if math.dist(chain[index],chain[next_index])>4.5:break
                    if audit.edge(chain[index],chain[next_index]) is None:far=next_index
                simplified.append(chain[far]);index=far
            return simplified
        for dx,dz in ((1,0),(-1,0),(0,1),(0,-1),(1,1),(1,-1),(-1,1),(-1,-1)):
            nxt=(key[0]+dx,key[1]+dz)
            if not walkable(nxt):continue
            point=position(nxt)
            distance_next=distance+math.dist(position(key),point)
            if distance_next>=cost.get(nxt,math.inf) or audit.edge(position(key),point) is not None:continue
            cost[nxt]=distance_next;parent[nxt]=key
            heapq.heappush(queue,(distance_next+math.dist(point,b),distance_next,nxt))
    return None

def main():
    parser=argparse.ArgumentParser();parser.add_argument('source');parser.add_argument('--output',default=str(ROOT/'native/data/policka_lanes.json'));parser.add_argument('--report',default=str(ROOT/'qa/policka_navigation_repair.json'));args=parser.parse_args()
    original=json.loads(Path(args.source).read_text());audit=Audit()
    polygon=[(x,-y) for x,y in json.loads((ROOT/'analysis/koridor.json').read_text())['en']]
    if sum(a[0]*b[1]-b[0]*a[1] for a,b in zip(polygon,polygon[1:]+polygon[:1]))<0:polygon.reverse()
    nodes=[];edges=set();grid={};remap={};buckets=defaultdict(list)
    def add(point):
        i=len(nodes);nodes.append([round(float(point[0]),4),round(float(point[1]),4)])
        buckets[math.floor(point[0]/SPACING),math.floor(point[1]/SPACING)].append(i)
        return i
    def nearby(point,radius):
        x,z=point;ix=math.floor(x/SPACING);iz=math.floor(z/SPACING);d=math.ceil(radius/SPACING)
        return (i for a in range(ix-d,ix+d+1) for b in range(iz-d,iz+d+1) for i in buckets[a,b] if math.dist(nodes[i],point)<=radius)
    def clear(point):
        h,hit=audit.sample(*point)
        return h is not None and hit is None
    def connect(a,b):
        if a==b:return False
        positions=tuple(sorted((tuple(nodes[a]),tuple(nodes[b]))))
        if positions in EXCLUDED_PHYSICS_EDGES:return False
        key=tuple(sorted((a,b)))
        if key in edges:return True
        if audit.edge(nodes[a],nodes[b]) is None:edges.add(key);return True
        return False
    for i,point in enumerate(original['points']):
        if inside(point,polygon) and clear(point):remap[i]=add(point)
    kept_streets=len(nodes)
    for a,b in original['edges']:
        if a in remap and b in remap:connect(remap[a],remap[b])
    original_kept_edges=len(edges)
    low=np.asarray(polygon).min(axis=0);high=np.asarray(polygon).max(axis=0)
    grid_counts=Counter()
    for ix in range(math.floor(low[0]/SPACING),math.ceil(high[0]/SPACING)+1):
        for iz in range(math.floor(low[1]/SPACING),math.ceil(high[1]/SPACING)+1):
            point=(ix*SPACING,iz*SPACING)
            if not inside(point,polygon):continue
            grid_counts['inside']+=1
            h,hit=audit.sample(*point)
            if h is None:grid_counts['unsupported']+=1;continue
            if hit:grid_counts['solid']+=1;continue
            grid[(ix,iz)]=add(point);grid_counts['free']+=1
    print('Grid nodes',dict(grid_counts),'street points',kept_streets,flush=True)
    for (x,z),a in grid.items():
        for dx,dz in ((1,0),(0,1),(1,1),(1,-1)):
            b=grid.get((x+dx,z+dz))
            if b is not None:connect(a,b)
    # Bridge the original surveyed street centre lines to open terrain with the
    # same full capsule and surface checks. Nearby surveyed nodes also rescue
    # narrow alleys whose width is smaller than the grid spacing.
    for a in range(kept_streets):
        for b in nearby(nodes[a],4.5):connect(a,b)
    endpoint_ids={}
    for label in ('defenders','attackers','sites'):
        endpoint_ids[label]=[]
        for point in original[label]:
            if not clear(point):raise ValueError('Blocked spawn/site '+str(point))
            a=add(point);endpoint_ids[label].append(a)
            for b in nearby(point,5.0):connect(a,b)
            if not any(a in edge for edge in edges):raise ValueError('Spawn/site disconnected '+str(point))
    components=connected(len(nodes),edges)
    main_set=set(components[0]);small=[]
    # Local complete visibility checks can reconnect small islands missed by the
    # regular sample grid without crossing the actual building or bench.
    fine_bridges=[]
    for comp in components[1:]:
        bridges=[]
        for a in comp:
            for b in nearby(nodes[a],10.0):
                if b in main_set:bridges.append((math.dist(nodes[a],nodes[b]),a,b))
        bridges.sort()
        for _,a,b in bridges:
            if not connect(a,b):continue
            distance=math.dist(nodes[a],nodes[b])
            pieces=max(1,math.ceil(distance/4.5))
            trace=[nodes[a]]+[[nodes[a][i]+(nodes[b][i]-nodes[a][i])*part/pieces for i in range(2)] for part in range(1,pieces)]+[nodes[b]]
            if any(audit.edge(x,y) is not None for x,y in zip(trace,trace[1:])):
                edges.remove(tuple(sorted((a,b))))
                continue
            main_set.update(comp)
            if pieces>1:
                edges.remove(tuple(sorted((a,b))))
                previous=a
                for point in trace[1:-1]:
                    middle=add(point);assert connect(previous,middle);main_set.add(middle);previous=middle
                assert connect(previous,b)
            break
        else:
            linked=False
            for _,a,b in bridges[:7]:
                trail=fine_route(nodes[a],nodes[b],audit,polygon)
                if trail is None:continue
                previous=a;new_nodes=[]
                for point in trail[1:-1]:
                    node=add(point);assert connect(previous,node);new_nodes.append(node);previous=node
                assert connect(previous,b)
                main_set.update(comp);main_set.update(new_nodes)
                fine_bridges.append({'from':nodes[a],'to':nodes[b],'added':len(new_nodes)})
                linked=True;break
            if not linked:small.append(comp)
    # Keep only paths reachable from both starts and both plants. Enclosed
    # building yards or islands do not send bots into sealed rooms.
    assert all(i in main_set for ids in endpoint_ids.values() for i in ids)
    omitted_streets=[i for i,new in remap.items() if new not in main_set]
    if omitted_streets:print('Surveyed street nodes still isolated',omitted_streets,flush=True)
    use=sorted(main_set);ids={i:k for k,i in enumerate(use)}
    result={'name':original['name'],'points':[nodes[i] for i in use],'edges':sorted([ids[a],ids[b]] for a,b in edges if a in ids and b in ids),
            **{k:original[k] for k in ('defenders','attackers','sites','attribution')}}
    stats={'original_points':len(original['points']),'original_edges':len(original['edges']),'clear_street_points':kept_streets,
           'kept_street_edges':original_kept_edges,'omitted_street_point_ids':omitted_streets,'blocked_street_point_ids':[i for i in range(len(original['points'])) if i not in remap],
           'grid_spacing_m':SPACING,'grid':dict(grid_counts),'all_components_before_reconnect':[len(c) for c in components],
           'fine_bridges':fine_bridges,'unreachable_islands':[{'size':len(c),'first':nodes[c[0]],'bounds':[np.asarray([nodes[i] for i in c]).min(axis=0).tolist(),np.asarray([nodes[i] for i in c]).max(axis=0).tolist()]} for c in small], 'final_nodes':len(result['points']),'final_edges':len(result['edges']),
           'physics_excluded_edges':[list(x) for x in EXCLUDED_PHYSICS_EDGES],
           'endpoint_ids':{k:[ids[i] for i in v] for k,v in endpoint_ids.items()},'checks':len(audit.cache)}
    final_components=connected(len(result['points']),[tuple(e) for e in result['edges']]);assert len(final_components)==1
    Path(args.output).write_text(json.dumps(result,ensure_ascii=False,separators=(',',':')))
    Path(args.report).write_text(json.dumps(stats,ensure_ascii=False,indent=2))
    print('Final graph',stats,flush=True)

if __name__=='__main__':main()
