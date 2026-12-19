import {createHash,randomUUID} from 'node:crypto';
import {execFileSync} from 'node:child_process';
import {readFile,readdir,stat,mkdir,writeFile,unlink,rename} from 'node:fs/promises';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import assert from 'node:assert/strict';
import {loadVersion,outputIdentity,inside,readJson,saveJson} from '../../../../../scripts/project.mjs';
import {rendererFiles} from '../../../../../scripts/renderer.mjs';

const folder=path.dirname(fileURLToPath(import.meta.url));
const v=await loadVersion(path.basename(path.resolve(folder,'../../..')),path.basename(path.resolve(folder,'..')));
const m=v.manifest, variant=m.variants[0], s=m.settings;
const seq=path.resolve(process.argv[2]);
const at=f=>inside(v.directory,f);
const hash=async f=>createHash('sha256').update(await readFile(f)).digest('hex');
const audio=inside(v.projectDirectory,m.inputs.audio.path);
const opening=path.resolve(process.argv[3]);
const python=process.env.METRO_PYTHON || '.venv/bin/python';
const ff=(args)=>execFileSync('ffmpeg',['-v','error','-n',...args],{encoding:'utf8'});
const packets=file=>ff(['-i',file,'-map','0:a:0','-c:a','copy','-f','hash','-hash','sha256','-']).trim();
const probe=file=>JSON.parse(execFileSync('ffprobe',['-v','error','-count_frames','-show_streams','-of','json',file])).streams;
assert.equal(m.status,'draft');
assert.equal(variant.output,null);
assert.equal(m.variants.length,1);
assert.equal(await hash(audio),m.inputs.audio.sha256);
assert.equal(Math.ceil(Number(probe(audio)[0].duration)*s.fps),s.target_frames);
for(const [key,file] of Object.entries(m.data))assert.equal(await hash(at(file)),m.data_hashes[key],file);
for(const input of Object.values(m.inputs))assert.equal(await hash(inside(v.projectDirectory,input.path)),input.sha256);
const files=await rendererFiles(v);
assert.deepEqual(files,m.renderer.files);
const records=(await readdir(at('runs'))).filter(k=>/^PLATES_.*\.json$/.test(k));
const batches=[];
const plates={ids:[],tools:{},frames:{}}, shots=await readJson(at('data/cuts.json'));
for(const file of records){
 const r=await readJson(at('runs/'+file));
 if(r.purpose!=='cycles-exposures')continue;
 assert.equal(r.status,'completed');assert.equal(r.width,s.width);assert.equal(r.samples,s.sampling.samples);
 assert.deepEqual([r.project_id,r.version,r.variant],[m.project_id,m.version,variant.id]);
 for(const [f,h] of Object.entries(r.inputs))assert.equal(await hash(at(f)),h);
 for(const [name,n] of Object.entries(r.jobs)){
    assert.equal((await readdir(inside(seq,name))).filter(f=>f.endsWith('.jpg')).length,Number(n));
    assert(!batches.includes(name));batches.push(name);
 }
 for(const [f,h] of Object.entries(r.frames))assert.equal(await hash(inside(seq,f)),h);
 plates.ids.push(r.id);Object.assign(plates.tools,r.tools);Object.assign(plates.frames,r.frames);
}
for(const cut of shots)if(cut.set.includes('_'))assert(batches.includes(cut.set),cut.set);
const parent=await readJson(at('provenance/opening.json'));
for(const [f,h] of Object.entries(parent.frames))assert.equal(await hash(inside(opening,f)),h);
assert.equal(shots.length,69);
assert.equal(shots.at(-1).end,s.target_frames);
assert(shots.every((v,j)=>v.start===(j?shots[j-1].end:0) && v.end>v.start));
const compileArgs=['-P',at('production/finish.py'),seq,opening,'preflight'];
execFileSync(python,compileArgs,{stdio:'inherit'});
if(process.argv[4]==='--check'){console.log('Sources and cuts OK');process.exit(0)}
const identity=outputIdentity(m,variant), dest=at(identity.path), part=dest+'.partial.mp4';
await mkdir(path.dirname(dest),{recursive:true});
assert(!(await readdir(path.dirname(dest))).includes(path.basename(dest)));
const now=()=>new Date().toISOString();
const log={id:'RUN_'+randomUUID(),project_id:m.project_id,version:m.version,started_at:now(),status:'running',purpose:'full-render',renderer_sha256:files[m.renderer.path],renderer_files:files,audio_sha256:m.inputs.audio.sha256,data_hashes:m.data_hashes,settings:s,request:m.request,treatment_sha256:await hash(at('TREATMENT.md')),tools:{...plates.tools,ffmpeg:execFileSync('ffmpeg',['-version'],{encoding:'utf8'}).split('\n')[0]},variants:[variant.id],plate_ids:[parent.plate_id,...plates.ids],exposures:Object.keys(plates.frames).length,outputs:[]};
const record=at('runs/'+log.id+'.json'),lock=at('.render.lock');
await writeFile(lock,log.id,{flag:'wx'});
try {
 await saveJson(record,log);
 execFileSync(python,['-P',at('production/finish.py'),seq,opening,'export',part],{stdio:'inherit'});
 const streams=probe(part),video=streams.find(q=>q.codec_type==='video');
 assert.deepEqual([video.width,video.height,video.avg_frame_rate,Number(video.nb_read_frames),Number(video.duration)],[s.width,s.height,s.fps+'/1',s.target_frames,s.duration_seconds]);
 assert.equal(packets(part),packets(audio));
 ff(['-xerror','-i',part,'-f','null','-']);
 await rename(part,dest);
 log.outputs.push({variant:variant.id,path:identity.path,sha256:await hash(dest),size_bytes:(await stat(dest)).size,full_decode:'passed',audio_packet_hash:packets(dest)});
 log.status='completed';console.log(log.outputs);
} catch(e) {log.status='failed';log.error=e.message;throw e;}
finally {log.ended_at=now();await saveJson(record,log);if(await readFile(lock,'utf8')===log.id)await unlink(lock);}

