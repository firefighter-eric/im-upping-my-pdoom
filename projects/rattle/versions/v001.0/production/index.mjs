import fs from 'node:fs';
import {createHash} from 'node:crypto';
import {execFileSync} from 'node:child_process';
import yaml from 'yaml';
import assert from 'node:assert/strict';
import {fileURLToPath} from 'node:url';
process.chdir(fileURLToPath(new URL('..',import.meta.url)));
const read=f=>JSON.parse(fs.readFileSync(f));
const sha=f=>createHash('sha256').update(fs.readFileSync(f)).digest('hex');
let m=read('manifest.json'),p=yaml.parse(fs.readFileSync('../../project.yaml','utf8'));
assert(m.status==='draft'&&!m.inputs.audio);
const takes=read('provenance/takes.json');
for(const f of fs.readdirSync('../../sources/audio').sort()){
 const path='sources/audio/'+f,filepath='../../'+path;
 const s=JSON.parse(execFileSync('ffprobe',['-v','error','-show_streams','-of','json',filepath])).streams[0];
 const take=takes.find(t=>f===t.take+'.wav');
 if(take)assert.equal(sha(filepath),take.sha256);
 const id=f.split('.')[0].toUpperCase(),kind=take?'tts-take':f.endsWith('.m4a')?'narrated-mix':f.includes('score')?'score-stem':'voice-stem';
 const item={id,path,kind,sha256:sha(filepath),duration_seconds:+s.duration,codec:s.codec_name,channels:s.channels,sample_rate:+s.sample_rate};
 p.sources.push(item);
 m.inputs[kind==='narrated-mix'?'audio':id]={source_id:id,path,sha256:item.sha256};
 if(kind==='narrated-mix'){
   assert.equal(+s.duration,55);
   m.settings.duration_seconds=+s.duration;m.settings.target_frames=Math.ceil(60*s.duration);
 }
}
assert.equal(p.sources.length,21);
m.renderer.sha256=sha(m.renderer.path);m.renderer.files={[m.renderer.path]:m.renderer.sha256};
m.data={};m.data_hashes={};
for(const dir of ['production','data','provenance'])for(const f of fs.readdirSync(dir)){
 const path=dir+'/'+f;
 if(path===m.renderer.path)continue;
 const name=path.replace(/[./-]/g,'_');m.data[name]=path;m.data_hashes[name]=sha(path);
}
fs.writeFileSync('../../project.yaml',yaml.stringify(p));fs.writeFileSync('manifest.json',JSON.stringify(m,null,2)+'\n');
console.log(m.settings,m.variants,m.inputs.audio,m.rights);
