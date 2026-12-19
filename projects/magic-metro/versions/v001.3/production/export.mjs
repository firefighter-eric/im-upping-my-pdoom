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
const overlays=['note',...Array.from({length:6},(_,i)=>'caption-'+i),'beat-3','beat-5'].flatMap(k=>['-i',at('assets/'+k+'.png')]);
const windows=[[0,82],[86,115],[120,178],[197,242],[256,309],[350,393],[184,196],[332,349]];
// Work in full resolution. Give each line a four-frame settle, preserving the silent beat.
const layers=[
 '[0:v]format=yuv444p,eq=contrast=1.052:brightness=0.009:saturation=1.125,vignette=angle=PI/9,scale=in_color_matrix=bt601:out_range=full,format=rgb24[plate]',
 '[plate][2:v]overlay=format=rgb[layer0]',
 ...windows.map(([a,b],i)=>"[layer"+i+"]["+(3+i)+":v]overlay=format=rgb:y='" + (i<=1?16:0) + "+" + ([3,5].includes(i)?0:8) + "*pow(max(0,1-(n-"+a+")/4),2)':enable='between(n,"+a+","+b+")'[layer"+(i+1)+"]"),
 '[layer8]scale=out_color_matrix=bt709:out_range=tv,format=yuv420p[v]'
].join(';');
const ff=(args)=>execFileSync('ffmpeg',['-v','error','-n',...args],{encoding:'utf8'});
const packets=file=>ff(['-i',file,'-map','0:a:0','-c:a','copy','-f','hash','-hash','sha256','-']).trim();
const probe=file=>JSON.parse(execFileSync('ffprobe',['-v','error','-count_frames','-show_streams','-of','json',file])).streams;
const image=n=>String(n).padStart(4,'0')+'.png';
if(process.argv[3]==='--still'){
 const frame=Number(process.argv[4]);
 ff(['-i',path.join(seq,image(frame)),'-i',audio,...overlays,'-filter_complex',layers.replaceAll('(n-', '('+(frame-1)+'-').replaceAll('between(n,','between('+(frame-1)+','),'-map','[v]','-frames:v','1',process.argv[5]]);
 process.exit(0);
}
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
assert.equal(records.length,1);
const plates=await readJson(at('runs/'+records[0]));
assert.equal(plates.status,'completed');
assert.equal(plates.purpose,'cycles-linear-sequence');
assert.deepEqual(plates.settings,s);
assert.deepEqual([plates.project_id,plates.version,plates.variant],[m.project_id,m.version,variant.id]);
for(const [file,h] of Object.entries(plates.inputs))assert.equal(await hash(at(file)),h);
assert.equal(Object.keys(plates.frames).length,s.target_frames);
assert.equal((await readdir(seq)).filter(f=>f.endsWith('.png')).length,s.target_frames);
for(let i=1;i<=s.target_frames;i++)assert.equal(await hash(path.join(seq,image(i))),plates.frames[image(i)]);
const identity=outputIdentity(m,variant), dest=at(identity.path), part=dest+'.partial.mp4';
await mkdir(path.dirname(dest),{recursive:true});
assert(!(await readdir(path.dirname(dest))).includes(path.basename(dest)));
const now=()=>new Date().toISOString();
const log={id:'RUN_'+randomUUID(),project_id:m.project_id,version:m.version,started_at:now(),status:'running',purpose:'full-render',renderer_sha256:files[m.renderer.path],renderer_files:files,audio_sha256:m.inputs.audio.sha256,data_hashes:m.data_hashes,settings:s,request:m.request,treatment_sha256:await hash(at('TREATMENT.md')),tools:{...plates.tools,ffmpeg:execFileSync('ffmpeg',['-version'],{encoding:'utf8'}).split('\n')[0]},variants:[variant.id],plates_id:plates.id,outputs:[]};
const record=at('runs/'+log.id+'.json'),lock=at('.render.lock');
await writeFile(lock,log.id,{flag:'wx'});
try {
 await saveJson(record,log);
 ff(['-framerate',String(s.fps),'-start_number','1','-i',path.join(seq,'%04d.png'),'-i',audio,...overlays,'-filter_complex',layers,'-map','[v]','-map','1:a:0','-c:v','libx264','-crf',String(s.crf),'-preset',s.preset,'-pix_fmt','yuv420p','-colorspace','bt709','-color_trc','bt709','-color_primaries','bt709','-c:a','copy','-movflags','+faststart',part]);
 const streams=probe(part),video=streams.find(q=>q.codec_type==='video');
 assert.deepEqual([video.width,video.height,video.avg_frame_rate,Number(video.nb_read_frames),Number(video.duration)],[s.width,s.height,s.fps+'/1',s.target_frames,s.duration_seconds]);
 assert.equal(packets(part),packets(audio));
 ff(['-xerror','-i',part,'-f','null','-']);
 await rename(part,dest);
 log.outputs.push({variant:variant.id,path:identity.path,sha256:await hash(dest),size_bytes:(await stat(dest)).size,full_decode:'passed',audio_packet_hash:packets(dest)});
 log.status='completed';console.log(log.outputs);
} catch(e) {log.status='failed';log.error=e.message;throw e;}
finally {log.ended_at=now();await saveJson(record,log);if(await readFile(lock,'utf8')===log.id)await unlink(lock);}

