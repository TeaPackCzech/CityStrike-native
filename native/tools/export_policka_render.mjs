// Run inside the exact released Polička HTML, after its full Three.js scene loads.
// Export all original visual geometry, textures and instance transforms for Godot.
import * as T from 'three';
import {GLTFExporter} from 'three/addons/exporters/GLTFExporter.js';

const output = new T.Group();
output.name = 'Policka_Render';
const materialMap = new Map();
const kinds = {};
const records = [];
const instances = [];
let vertexCount = 0;
let renderedTriangles = 0;
const pixelTexture = new Map();

function base64Floats(data) {
    const bytes = new Uint8Array(new Float32Array(data).buffer);
    let encoded = '';
    for (let i=0; i<bytes.length; i+=32768) encoded+=String.fromCharCode(...bytes.subarray(i,i+32768));
    return btoa(encoded);
}
function textureName(texture) {
    return texture?.name || '';
}
function identify(mat, object) {
    const code = mat.onBeforeCompile.toString();
    const texture = textureName(mat.map);
    if (object.name === 'Terrain') return ['ground',{}];
    if (object.name === 'Water_pond') return ['water',{}];
    if (mat.name.includes('automotive')) return ['car',{}];
    if (code.includes('backUv') || code.includes('nWorld') && code.includes('nearUv')) return ['glass_interior',{}];
    const key = mat.customProgramCacheKey();
    if (key === 'NaValechDeck') return ['surface',{family:'deck'}];
    if (key.includes('sqrt(y)')) {
        let family = 'generic';
        if (key.includes('.895 +')) family='plaster';
        else if (key.includes('.52+sqrt')) family='wall';
        else if (key.includes('.50+sqrt')) family='tile';
        else if (key.includes('.58+sqrt')) family='paving';
        return ['surface',{family,tint:key.endsWith('.16')?.16:key.endsWith('.09')?.09:.012}];
    }
    if (mat.alphaTest > 0) return ['foliage',{cutoff:mat.alphaTest,branch: key==='policka-sprays'}];
    if (object.parent?.name.startsWith('Grass') || object.name.includes('ostřice')) return ['grass',{}];
    if (code.includes('barkUV') || texture.endsWith('bark.webp')) return ['bark',{}];
    return ['standard',{}];
}
function convertMaterial(mat, object) {
    const [kind,params]=identify(mat,object);
    const id=mat.uuid+':'+kind;
    if (materialMap.has(id)) return materialMap.get(id);
    const isBasic=mat.isMeshBasicMaterial;
    const converted = kind==='water' ? new T.MeshStandardMaterial({color:0x245459,roughness:.13,metalness:.2,side:T.DoubleSide}) :
        isBasic ? new T.MeshBasicMaterial() : new T.MeshStandardMaterial();
    if (kind!=='water') {
        converted.color.copy(mat.color || new T.Color(0xffffff));
        converted.opacity=mat.opacity??1;
        converted.transparent=mat.transparent??false;
        converted.alphaTest=mat.alphaTest||0;
        converted.side=mat.side;
        converted.vertexColors=mat.vertexColors||false;
        converted.map=mat.map||null;
        if (!isBasic) {
            converted.roughness=mat.roughness??(mat.isMeshPhongMaterial?.9:.83);
            converted.metalness=mat.metalness??0;
            converted.normalMap=mat.normalMap||null;
            if (mat.normalScale) converted.normalScale.copy(mat.normalScale);
            if (mat.emissive) converted.emissive.copy(mat.emissive).multiplyScalar(mat.emissiveIntensity??1);
        }
        if (kind === 'car') {
            converted.vertexColors=true;
            converted.roughness=.27;
            converted.metalness=.4;
        }
    }
    converted.name='ART_'+String(materialMap.size).padStart(3,'0')+'_'+kind;
    kinds[converted.name]={kind,params,texture:textureName(converted.map),env:mat.envMapIntensity??1,source:mat.name||mat.type};
    materialMap.set(id,converted);
    return converted;
}
function geometryFor(object) {
    const g=object.geometry.clone();
    // The source contains several shader-specific attributes. Their semantics
    // are processed below (for the automobile) or by the matching native shader.
    for (const attr of Object.keys(g.attributes)) if (!['position','normal','uv','uv1','color','tangent'].includes(attr)) g.deleteAttribute(attr);
    if (!g.getAttribute('normal')) g.computeVertexNormals();
    return g;
}
function geometryTriangles(g) { return (g.index?.count??g.attributes.position.count)/3; }
function addMesh(name,g,material,world,object,base=false) {
    const mesh=new T.Mesh(g,material);
    mesh.name=name; mesh.matrixAutoUpdate=false; mesh.matrix.copy(world);
    output.add(mesh);
    const triangles=geometryTriangles(g);
    vertexCount+=g.attributes.position.count;
    records.push({name,source:object.name,parent:object.parent?.name??'',shadow:object.castShadow,base,triangles,materials:[material].flat().map(m=>m.name)});
    return mesh;
}
function exportCars(object) {
    const g=object.geometry;
    const material=convertMaterial(object.material,object);
    const paint=g.getAttribute('paintWeight'),finish=g.getAttribute('finish'),plate=g.getAttribute('plateIndex');
    const position=g.getAttribute('position'),color=g.getAttribute('color'),uv=g.getAttribute('uv');
    if (!paint||!finish||!plate||!color||!uv) throw Error('Car shader data missing');
    const transform=new T.Matrix4(),world=new T.Matrix4(),tint=new T.Color();
    for(let i=0;i<object.count;i++) {
        object.getMatrixAt(i,transform);object.getColorAt(i,tint);world.multiplyMatrices(object.matrixWorld,transform);
        const geom=geometryFor(object), rgb=new Float32Array(position.count*3), mapUV=new Float32Array(position.count*2), properties=new Float32Array(position.count*2);
        const plateIndex=plate.getX(i);
        for(let v=0;v<position.count;v++) {
            const w=Math.min(1,paint.getX(v)),skylight=paint.getX(v)>1.5&&(plateIndex*7)%13>5;
            rgb[v*3]=skylight?.007:color.getX(v)*(1-w+tint.r*w);
            rgb[v*3+1]=skylight?.012:color.getY(v)*(1-w+tint.g*w);
            rgb[v*3+2]=skylight?.017:color.getZ(v)*(1-w+tint.b*w);
            mapUV[2*v]=(uv.getX(v)+plateIndex%4)/4;
            mapUV[2*v+1]=(uv.getY(v)+Math.floor(plateIndex/4))/13;
            properties[2*v]=skylight?.096:finish.getX(v);
            // glTF flips both UV sets; Godot shader reads 1-UV2.y.
            properties[2*v+1]=skylight?.58:finish.getY(v);
        }
        geom.setAttribute('color',new T.BufferAttribute(rgb,3));
        geom.setAttribute('uv',new T.BufferAttribute(mapUV,2));
        geom.setAttribute('uv1',new T.BufferAttribute(properties,2));
        addMesh('ART_car_'+records.length,geom,material,world,object);
        renderedTriangles+=geometryTriangles(geom);
    }
}
function exportInstances(object,material) {
    const geometry=geometryFor(object),name='ART_base_'+records.length;
    addMesh(name,geometry,material,new T.Matrix4(),object,true);
    const cellSize=object.name.includes('jemná stébla')?24:object.parent?.name.startsWith('Grass')?48:96;
    const transform=new T.Matrix4(),world=new T.Matrix4(),tint=new T.Color();
    const cells=new Map();
    for(let i=0;i<object.count;i++) {
        object.getMatrixAt(i,transform);
        world.multiplyMatrices(object.matrixWorld,transform);
        const a=world.elements;
        if (!a.every(Number.isFinite)) throw Error('Nonfinite instance transform '+object.name);
        if(object.instanceColor) object.getColorAt(i,tint);else tint.setRGB(1,1,1);
        const cell=Math.floor(a[12]/cellSize)+','+Math.floor(a[14]/cellSize);
        if(!cells.has(cell))cells.set(cell,[]);
        const buffer=cells.get(cell);
        // Godot 3x4 row-major transform, then linear RGBA.
        buffer.push(a[0],a[4],a[8],a[12],a[1],a[5],a[9],a[13],a[2],a[6],a[10],a[14],tint.r,tint.g,tint.b,1);
    }
    for(const [cell,data] of cells) instances.push({base:name,cell,count:data.length/16,buffer:base64Floats(data)});
    renderedTriangles+=geometryTriangles(geometry)*object.count;
}
async function save(name,bytes,type='application/octet-stream') {
    const buffer=new Uint8Array(await new Blob([bytes],{type}).arrayBuffer());
    const chunk=512*1024;
    for(let offset=0;offset<buffer.length;offset+=chunk) {
        let raw='';const slice=buffer.subarray(offset,offset+chunk);
        for(let i=0;i<slice.length;i+=32768) raw+=String.fromCharCode(...slice.subarray(i,i+32768));
        await globalThis.__writeChunk(name,btoa(raw),offset,buffer.length);
    }
}

function readGroundTextures(terrain) {
    const shader={uniforms:{},fragmentShader:'#include <common>\n#include <map_fragment>\n#include <normal_fragment_maps>',vertexShader:''};
    terrain.material.onBeforeCompile(shader);
    for(const key of ['groundAO','lawnN','roadN']) pixelTexture.set(key,shader.uniforms[key].value);
    pixelTexture.set('paversN',terrain.material.normalMap);
}
async function saveTexture(name,texture) {
    const img=texture.image;
    const canvas=document.createElement('canvas');canvas.width=img.width;canvas.height=img.height;
    const ctx=canvas.getContext('2d');
    if(img.data) {
        ctx.putImageData(new ImageData(new Uint8ClampedArray(img.data),img.width,img.height),0,0);
        // Three's DataTexture uses bottom-up UV rows, as does its normal generator.
        if(!texture.flipY) {
            const copy=document.createElement('canvas');copy.width=canvas.width;copy.height=canvas.height;
            copy.getContext('2d').drawImage(canvas,0,0);ctx.clearRect(0,0,canvas.width,canvas.height);
            ctx.translate(0,canvas.height);ctx.scale(1,-1);ctx.drawImage(copy,0,0);
        }
    } else ctx.drawImage(img,0,0);
    await save(name+'.png',await new Promise(resolve=>canvas.toBlob(resolve)),'image/png');
}

globalThis.exportPolickaForGodot=async()=>{
    const {scene}=globalThis.__renderScene;
    scene.updateMatrixWorld(true);
    readGroundTextures(scene.getObjectByName('Terrain'));
    const objects=[];scene.traverse(o=>{if(o.isMesh)objects.push(o)});
    const inventory=objects.map(o=>({name:o.name,parent:o.parent?.name,count:o.count||1,vertices:o.geometry.attributes.position.count,triangles:geometryTriangles(o.geometry),material:[o.material].flat().map(m=>[m.type,m.name,m.customProgramCacheKey().slice(0,95)])}));
    console.log('CITY scene mesh objects',objects.length,'instances',objects.reduce((s,o)=>s+(o.isInstancedMesh?o.count:0),0));
    for (const object of objects) {
        if(object.material.name?.includes('automotive')) {exportCars(object);continue;}
        const materials=[object.material].flat().map(m=>convertMaterial(m,object));
        const material=Array.isArray(object.material)?materials:materials[0];
        if(object.isInstancedMesh) {exportInstances(object,material);continue;}
        const g=geometryFor(object);
        addMesh('ART_mesh_'+records.length,g,material,object.matrixWorld,object);
        renderedTriangles+=geometryTriangles(g);
    }
    console.log('CITY glTF geometry',records.length,vertexCount,'vertices,',renderedTriangles,'rendered triangles, instance groups',instances.length);
    // Metadata includes exact source names and roles so native materials and culling
    // can be configured without guessing from their imported texture names.
    await save('policka_render.json',JSON.stringify({records,materials:kinds,instances,inventory,vertexCount,renderedTriangles}),'application/json');
    for (const [name,tex] of pixelTexture) await saveTexture(name,tex);
    console.log('CITY exporting binary GLB');
    const glb=await new GLTFExporter().parseAsync(output,{binary:true,onlyVisible:false,trs:false,maxTextureSize:4096});
    await save('policka_render.glb',glb);
    console.log('CITY saved GLB',glb.byteLength);
    return {meshes:records.length,vertexCount,renderedTriangles,instanceGroups:instances.length,bytes:glb.byteLength};
};
