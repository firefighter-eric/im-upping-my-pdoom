// Single-use timing probe of the original v001.11 pipeline. No video or original paths are written.
import {readFileSync,writeFileSync,existsSync,mkdirSync,openSync,closeSync} from 'node:fs'
import {join,resolve} from 'node:path'
import {execFileSync} from 'node:child_process'
import {createHash} from 'node:crypto'
const self=import.meta.dirname, base=resolve(self,'../../../../..')
const source=resolve(self,'../../v001.11'), production=join(source,'production')
const cache=join(base,'.cache/starship-fpv/v001.11'), probe=join(base,'.cache/starship-fpv/v001.13-lab')
const run=join(self,'../runs/reference-times.csv'), record=join(self,'../runs/reference-timing.json')
const sha=p=>createHash('sha256').update(readFileSync(p)).digest('hex')
const info=JSON.parse(readFileSync(join(source,'manifest.json')))
const file=n=>readFileSync(join(production,n),'utf8')
if(existsSync(run)||existsSync(record))throw Error('A reference probe already exists')
for(const [k,n]of Object.entries(info.data))if(sha(join(source,n))!==info.data_hashes[k])throw Error(n)
for(const [k,s]of Object.entries(JSON.parse(readFileSync(join(source,'runs/geometry-check.json'))).files))
  if(sha(join(cache,k))!==s)throw Error('Incorrect cached geometry '+k)
const expected=JSON.parse(readFileSync(join(source,'runs/active.json'))).sha256
if(sha(join(cache,'cues.bin'))!==expected)throw Error('Cues mismatch')
const lib=join(cache,'offline.metal')
const shader=sha(lib)
if(shader!=='f63290099746f21e62c1ef98a847178f5eea463b826a67bd79c4454441843dff')throw Error('Shader mismatch')
const original=file('render.mm')
const out=join(probe,'reference-probe.mm')
const marker='        read(buffer,bytes);'
if(!original.includes(marker))throw Error('Unexpected pipeline')
const instrument=original.slice(0,original.indexOf('int main(')).replace(marker,marker+
  '\n        measuredGPU=1000.*(buffer.GPUEndTime-buffer.GPUStartTime);').replace('struct Film {','struct Film {\n    double measuredGPU=-1;')
const main=String.raw`
int main(int argc,char**argv) {
    @autoreleasepool {
        if(argc!=3)return 2;
        try {
            auto start=chrono::steady_clock::now();
            Film film(720,argv[1],argv[2]);
            fprintf(stderr,"Device %s, initialization %.3fs\n",film.device.name.UTF8String,chrono::duration<double>(chrono::steady_clock::now()-start).count());
            vector<unsigned char> data(film.width*film.height*4);
            printf("source_frame,warmup,gpu_ms,wall_ms\n");
            for(int first:{1260,2430,2700}){
                for(int i=-1;i<120;i++)@autoreleasepool {
                    auto s=chrono::steady_clock::now();
                    film.render(first+i,data.data(),subframes);
                    double ms=chrono::duration<double,milli>(chrono::steady_clock::now()-s).count();
                    printf("%d,%d,%.6f,%.6f\n",first+i,int(i<0),film.measuredGPU,ms);
                    fflush(stdout);
                    if(i<0||i%20==19)fprintf(stderr,"f%d  GPU %.2fms / wall %.2fms\n",first+i,film.measuredGPU,ms);
                }
            }
            return 0;
        }catch(const exception&e){
            fprintf(stderr,"%s\n",e.what());
            return 1;
        }
    }
}
`
mkdirSync(probe,{recursive:true})
writeFileSync(out,instrument+main)
const binary=join(probe,'reference-probe')
execFileSync('xcrun',['--sdk','macosx','clang++','-std=c++20','-Wall','-O3','-fobjc-arc','-DSHUTTER_STEPS=13','-DBANK_OUT=112','-framework','Foundation','-framework','Metal','-I',production,out,'-o',binary],{stdio:'inherit'})
if(process.argv[2]==='--build')process.exit(0)
if(process.argv[2]!=='--time')throw Error('Use --time')
const desc={project_id:info.project_id,version:'v001.13',purpose:'non-deliverable-timing-only',reference:'v001.11',status:'running',
   intervals:[[1260,1380],[2430,2550],[2700,2820]],per_interval_warmup:1,format:'720x1280, shutter 13, 4 rays each',outputs:'no video written',
   clock:'MTLCommandBuffer.GPUEndTime-GPUStartTime; wall includes readback, excludes video encode and IO',started_at:new Date().toISOString(),
   hashes:{probe:sha(import.meta.filename),compiled_source:sha(out),shader,cues:expected,parent_manifest:sha(join(source,'manifest.json')),executable:sha(binary),coast:sha(join(cache,'coast.rgba')),volume:sha(join(cache,'volume.bin'))}}
writeFileSync(record,JSON.stringify(desc,null,2)+'\n',{flag:'wx'})
const fd=openSync(run,'wx')
try{
 execFileSync(binary,[cache,lib],{stdio:['ignore',fd,'inherit']})
 desc.status='completed'
}catch(e){desc.status='failed';desc.error=String(e.status);throw e}
finally{
 closeSync(fd)
 desc.ended_at=new Date().toISOString();desc.sha256=sha(run)
 writeFileSync(record,JSON.stringify(desc,null,2)+'\n')
}
