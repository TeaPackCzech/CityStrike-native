// The only modification to the released HTML is exposing its already-built scene.
// This keeps the geometry and texture generators identical to the photographed views.
const fs=require('node:fs');
const path=require('node:path');
const crypto=require('node:crypto');
const root=path.resolve(__dirname,'../..');
const mods=path.join(root,'.work/viewer/node_modules');
const {chromium}=require(path.join(root,'.work/browser/node_modules/playwright-core'));
const esbuild=require(path.join(mods,'esbuild'));
const folder=process.argv[2]||path.join(root,'.work/native-map-match/export');
const source=path.join(root,'build/Policka.html');
async function main(){
    fs.mkdirSync(folder,{recursive:true});
    const original=fs.readFileSync(source,'utf8');
    const hash=crypto.createHash('sha256').update(original).digest('hex');
    const proof=JSON.parse(fs.readFileSync(path.join(root,'qa/rendery-4k.json'),'utf8'));
    if(hash!==proof.source_sha256)throw Error('The rendered reference and scene source differ');
    const marker='document.body.classList.add("ready")';
    if(original.split(marker).length!==2)throw Error('Unexpected published HTML format');
    const html=original.replace(marker,'globalThis.__renderScene={scene:l,mesh:c,renderer:t,key:h},'+marker);
    const injected=path.join(folder,'Policka-export.html');
    fs.writeFileSync(injected,html);
    const program=await esbuild.build({entryPoints:[path.join(__dirname,'export_policka_render.mjs')],bundle:true,format:'iife',write:false,nodePaths:[mods],minify:true});
    const ctx=await chromium.launchPersistentContext(path.join(folder,'browser-profile'),{
        executablePath:path.join(root,'.work/browser/chrome-headless-shell-mac-arm64/chrome-headless-shell'),headless:true,
        viewport:{width:1280,height:720},acceptDownloads:true,downloadsPath:folder,timeout:180000,
        args:['--disable-crash-reporter','--disable-breakpad','--disable-crashpad-for-testing','--disable-background-networking','--disk-cache-dir='+path.join(folder,'cache'),'--enable-webgl','--use-angle=metal','--enable-gpu']});
    try{
        const p=ctx.pages()[0]||await ctx.newPage();
        p.on('pageerror',err=>console.error('Page error',err.message));
        p.on('console',m=>{if(m.text().startsWith('CITY')||['error','warning'].includes(m.type()))console.log(m.type(),m.text().slice(0,800));});
        const files=new Map();
        await p.exposeBinding('__writeChunk',(_,name,encoded,offset,total)=>{
            if(!/^[a-zA-Z0-9_]+\.(json|png|glb)$/.test(name))throw Error('Invalid export filename');
            if(offset===0)files.set(name,{file:fs.openSync(path.join(folder,name+'.part'),'w'),size:0,total});
            const item=files.get(name),chunk=Buffer.from(encoded,'base64');
            if(!item||item.size!==offset||item.total!==total)throw Error('Unexpected chunk offset');
            fs.writeSync(item.file,chunk);item.size+=chunk.length;
            if(item.size===total){fs.closeSync(item.file);fs.renameSync(path.join(folder,name+'.part'),path.join(folder,name));}
        });
        await p.goto('file://'+encodeURI(injected),{waitUntil:'domcontentloaded',timeout:200000});
        await p.locator('body.ready').waitFor({timeout:240000});
        await p.addScriptTag({content:program.outputFiles[0].text});
        const stats=await p.evaluate(()=>globalThis.exportPolickaForGodot());
        if([...files.values()].some(f=>f.size!==f.total))throw Error("Incomplete export");
        fs.writeFileSync(path.join(folder,'proof.json'),JSON.stringify({html_sha256:hash,...stats},null,2));
        console.log('CITY verified files',files.size,JSON.stringify(stats));
        fs.unlinkSync(injected);
    }finally{await ctx.close()}
}
main().catch(e=>{console.error(e);process.exitCode=1;});
