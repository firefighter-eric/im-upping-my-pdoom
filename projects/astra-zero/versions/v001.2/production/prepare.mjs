import fs from 'node:fs';
import crypto from 'node:crypto';
import YAML from 'yaml';
import {fileURLToPath} from 'node:url';
process.chdir(fileURLToPath(new URL('..',import.meta.url)));
if(fs.readdirSync('runs').some(p=>p.startsWith('RUN_'))) throw Error('Already bound to a render');
const hash=f=>crypto.createHash('sha256').update(fs.readFileSync(f)).digest('hex');
const m=JSON.parse(fs.readFileSync('manifest.json'));
if(m.version!=='v001.2'||m.status!=='draft') throw Error('Prepare opening draft only');
const id=m.project_id, audio='sources/audio/ASTRA_ZERO_001_voiced_v001.m4a', report='sources/references/report-v002.md';
const info=JSON.parse(fs.readFileSync('provenance/music.json'));
const metadata=YAML.parse(fs.readFileSync('../../project.yaml','utf8'));
const original=metadata.original_music.find(t=>t.id===info.source_id);
if(original.sha256!==info.sha256||original.sha256!==hash('../../'+original.path)||hash('../../'+audio)!==info.aacSHA256)throw Error('Input changed');
const dry='sources/audio/ASTRA_ZERO_001_narration_v001.wav';
const takes=JSON.parse(fs.readFileSync('provenance/takes.json'));
const cast=JSON.parse(fs.readFileSync('provenance/cast.json'));
const plan=JSON.parse(fs.readFileSync('data/voice.json'));
const specs={codec:'pcm_s16le',sample_rate:24000,channels:1};
if(takes.length!==11 || plan.speaker!=='Serena' || plan.tempo!==1.2 || cast.voices.length!==4) throw Error('Check voice selection');
const sources=[
 {id:id+'_REPORT_002',kind:'fact-notes',path:report,sha256:hash('../../'+report)},
 {id:id+'_VOICED_001',kind:'narrated-mix',path:audio,sha256:info.aacSHA256,codec:'aac',sample_rate:48000,channels:2,duration_seconds:info.excerpt_duration,original:original.id},
 {id:id+'_NARRATION_001',kind:'voice-stem',path:dry,sha256:info.narrationSHA256,codec:'pcm_s24le',sample_rate:48000,channels:1,duration_seconds:info.excerpt_duration,speaker:plan.speaker,tempo:plan.tempo},
 ...takes.map(t=>({id:t.id,kind:'tts-take',path:t.path,sha256:t.sha256,...specs,duration_seconds:t.seconds,speaker:t.params.speaker,model:t.repo,revision:t.revision})),
];
const castMedia=[];
for (const row of cast.voices) {
 const fields={...specs,duration_seconds:row.seconds,speaker:row.speaker,model:row.model,revision:row.revision};
 castMedia.push({id:row.id,kind:'tts-audition',path:cast.path+'/'+row.raw,sha256:row.sha256,...fields},
   {id:row.id+'_GAIN',kind:'level-matched-audition',path:cast.path+'/'+row.file,sha256:row.matchedSHA256,...fields});
}
castMedia.push({id:cast.compilation.id,kind:'voice-comparison',path:cast.path+'/'+cast.compilation.file,sha256:cast.compilation.sha256,...specs,duration_seconds:cast.compilation.length});
for(const source of [...sources,...castMedia]){
  if(hash('../../'+source.path)!==source.sha256)throw Error('Input changed '+source.path);
  const old=metadata.sources.find(t=>t.id===source.id);
  if(!old)metadata.sources.push(source);
  else if(JSON.stringify(old)!==JSON.stringify(source))throw Error('Already registered '+old.id);
}
metadata.title='Astra 是怎么在自动售货机测评里赚到 10⁴⁸ 美元的？';
metadata.rights.music='Kevin MacLeod • CC BY 4.0 • 各版本的节选与处理见对应 provenance/music.json。';
metadata.rights.narration='本地 Qwen3-TTS-12Hz-1.7B-CustomVoice-8bit 预设音色。参考节目未用于合成或混音。其他权利 TBD。';
fs.writeFileSync('../../project.yaml',YAML.stringify(metadata));
const title=metadata.title;
const beats=['标题和 6.3 单局纪录','Andon Labs 的 AI 模拟经营测试','500 美元，365 天','谈进价、补库存、定售价、办退款','一年后只看银行余额','此前最高分，Gemini 4 Neon 多局平均','切回 GPT-6.2 Astra 的一局，从薯片开始','切面钻石，单颗成本','售货机挂牌价','第 66 天成交','不同口径的金额对照与悬念'];
const timing=beats.map((event,i)=>({event,beat:i*8,start:i*8*60/122,end:(i+1)*8*60/122,firstFrame:Math.ceil(i*8*60/122*30),speechStart:info.edits[i].start48k/48000,speechEnd:info.edits[i].stop48k/48000,caption:plan.lines[i].caption}));
fs.writeFileSync('data/timing.json',JSON.stringify({title,unit:'seconds',bpm:122,audio_offset:0,timing,source:'data/scores.json'},null,2)+'\n');
const settings={width:1920,height:1080,fps:30,duration_seconds:info.excerpt_duration,target_frames:Math.ceil(info.excerpt_duration*30),sampling:{mode:'fixed',samples:4,shutter:0.2},crf:17,preset:'fast'};
const data={...m.data,opening:'production/intro.hpp',narration:'data/voice.json',tts:'production/voice.py',takes:'provenance/takes.json',auditions:'provenance/cast.json',cast_script:'production/cast.py',cast_levels:'production/assemble_cast.py',captions:'data/zh-CN.srt',timing_test:'provenance/qa_intro.py'};
const inputs=Object.fromEntries(sources.map(({id:source_id,path,sha256},i)=>[['report','audio','dry'][i]??('line'+(i-2)),{source_id,path,sha256}]));
const entry=m.renderer.path;
const {generation_id}=m.variants[0];
Object.assign(m,{request:['依据 Andon Labs 文章制作类似 I’m Upping My P(doom) 的动画，配乐与时长先讨论。','前面要先交代背景，让没听过这个 benchmark 的人能看懂。','以 Astra 如何在售货机测评里赚到 10 的多少次方为题。','加入中文 TTS，并参考橘鸦 Juya 最新一期早报的讲述节奏。','本地四个女声试听后选择 ② Serena，旁白加速到 1.2 倍。'],title,model:'Codex GPT-6 / '+plan.repo,method:'CoreGraphics, 88 beats at 122 BPM. MLX Qwen3-TTS Serena, Mandarin, atempo 1.2, music ducking, stereo AAC.',renderer:{...m.renderer,sha256:hash(entry),files:{[entry]:hash(entry)}},settings,inputs,data,data_hashes:Object.fromEntries(Object.entries(data).map(([k,v])=>[k,hash(v)])),variants:[{id:'opening',label:'中文女声开场 · Serena 1.2×',generation_id,description:'标题、规则、前纪录、6.2 单局开端、第一次成交。',known_issues:['仅开场样片。A 曲为临时配乐，旁白为本地 Serena 1.2 倍速，正片配乐和时长待讨论。'],output:null}],rights:{status:'TBD',music:'Kevin MacLeod, Voxel Revolution. CC BY 4.0, excerpt / level / fade.'},validation:{}});
fs.writeFileSync('manifest.json',JSON.stringify(m,null,2)+'\n');
