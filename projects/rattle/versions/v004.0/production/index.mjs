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
assert(m.status==='draft'&&m.version==='v004.0'&&m.settings.fps===30&&m.settings.width===1280);
for (const x of Object.values(m.inputs)) {
 assert(p.sources.some(a=>a.id===x.source_id&&a.path===x.path&&a.sha256===x.sha256));
 assert.equal(sha('../../'+x.path),x.sha256);
}
const seconds=+execFileSync('ffprobe',['-v','error','-show_entries','stream=duration','-of','csv=p=0','../../'+m.inputs.audio.path]);
assert.equal(seconds,m.settings.duration_seconds);
assert.equal(Math.ceil(seconds*m.settings.fps),m.settings.target_frames);
m.renderer.sha256=sha(m.renderer.path);m.renderer.files={[m.renderer.path]:m.renderer.sha256};
m.data={};m.data_hashes={};
for(const dir of ['production','data','provenance'])for(const f of fs.readdirSync(dir)){
 const path=dir+'/'+f;
 if(path===m.renderer.path)continue;
 const name=path.replace(/[./-]/g,'_');m.data[name]=path;m.data_hashes[name]=sha(path);
}
fs.writeFileSync('manifest.json',JSON.stringify(m,null,2)+'\n');
console.log(m.settings,m.variants,m.inputs.audio,m.rights);
