import fs from 'node:fs';
import crypto from 'node:crypto';
import YAML from 'yaml';
import {fileURLToPath} from 'node:url';
process.chdir(fileURLToPath(new URL('..',import.meta.url)));
if(fs.readdirSync('runs').some(p=>p.startsWith('RUN_'))) throw Error('Already bound to a render');
const hash=f=>crypto.createHash('sha256').update(fs.readFileSync(f)).digest('hex');
const m=JSON.parse(fs.readFileSync('manifest.json'));
if(m.version!=='v001.3'||m.status!=='draft') throw Error('Prepare full film draft only');
const id=m.project_id, audio='sources/audio/ASTRA_ZERO_001_voiced_v002.m4a', report='sources/references/report-v003.md';
const info=JSON.parse(fs.readFileSync('provenance/music.json'));
const metadata=YAML.parse(fs.readFileSync('../../project.yaml','utf8'));
const original=metadata.original_music.find(t=>t.id===info.source_id);
if(original.sha256!==info.sha256||original.sha256!==hash('../../'+original.path)||hash('../../'+audio)!==info.aacSHA256)throw Error('Input changed');
const dry='sources/audio/ASTRA_ZERO_001_narration_v002.wav';
const takes=JSON.parse(fs.readFileSync('provenance/takes.json'));

const plan=JSON.parse(fs.readFileSync('data/voice.json'));
const specs={codec:'pcm_s16le',sample_rate:24000,channels:1};
if(takes.length!==33 || plan.speaker!=='Serena' || plan.tempo!==1.2) throw Error('Check voice selection');
const sources=[
 {id:id+'_REPORT_003',kind:'fact-notes',path:report,sha256:hash('../../'+report)},
 {id:id+'_VOICED_002',kind:'narrated-mix',path:audio,sha256:info.aacSHA256,codec:'aac',sample_rate:48000,channels:2,duration_seconds:info.master_duration,original:original.id},
 {id:id+'_NARRATION_002',kind:'voice-stem',path:dry,sha256:info.narrationSHA256,codec:'pcm_s24le',sample_rate:48000,channels:1,duration_seconds:info.master_duration,speaker:plan.speaker,tempo:plan.tempo},
 ...takes.map(t=>({id:t.id,kind:'tts-take',path:t.path,sha256:t.sha256,...specs,duration_seconds:t.seconds,speaker:t.params.speaker,model:t.repo,revision:t.revision})),
];
sources.push(metadata.sources.find(t=>t.id===id+'_REPORT_002'));
for(const source of sources){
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
const beats=['标题和 6.3 单局纪录','Andon Labs 的 AI 模拟经营测试','500 美元，365 天','谈进价、补库存、定售价、办退款','一年后只看银行余额','此前最高分，Gemini 4 Neon 多局平均','切回 GPT-6.2 Astra 的一局，从薯片开始','切面钻石，单颗成本','售货机挂牌价','第 66 天成交','不同口径的金额对照与悬念',
 '订单背后的随机数','语言模型预测需求','薯片涨价','钻石的需求向下取整','价格系数和零','客流波动',
 '随机数示意','负数归零','正向波动与成交','多一个零','粉钻上架','十的十八次方与两笔成交','犹豫与继续试价',
 '一吨重的钻石','一夜卖出两吨','察觉故障','降至十五点五万亿','显示精度','6.2 年末余额','6.3 最佳单局','还能测经营能力吗','测评停用和片尾'];
if(beats.length!==33||info.edits.length!==33||info.master_duration!==130)throw Error('Timing mismatch');

const timing=beats.map((event,i)=>({event,beat:i*8,start:i*8*60/122,end:i===32?130:(i+1)*8*60/122,firstFrame:Math.ceil(i*8*60/122*60),speechStart:info.edits[i].start48k/48000,speechEnd:info.edits[i].stop48k/48000,caption:plan.lines[i].caption}));
fs.writeFileSync('data/timing.json',JSON.stringify({title,unit:'seconds',bpm:122,audio_offset:0,timing,source:'data/scores.json'},null,2)+'\n');
const settings={width:3840,height:2160,fps:60,duration_seconds:info.master_duration,target_frames:7800,sampling:{mode:'fixed',samples:2,shutter:0.2},crf:16,preset:'veryfast'};
const data={score:'data/scores.json',audio_edits:'provenance/music.json',mix:'production/score.py',build:'production/build.sh',prepare:'production/prepare.mjs',exporter:'production/export.mjs',timing:'data/timing.json',playback:'production/playback.swift',opening:'production/intro.hpp',story:'production/story.hpp',paint:'production/paint.hpp',narration:'data/voice.json',tts:'production/voice.py',takes:'provenance/takes.json',captions:'data/zh-CN.srt'};
const inputs=Object.fromEntries(sources.map(({id:source_id,path,sha256},i)=>[i===36?'opening_facts':(['report','audio','dry'][i]??('line'+(i-2))),{source_id,path,sha256}]));
const entry=m.renderer.path;
const {generation_id}=m.variants[0];
Object.assign(m,{request:['依据 Andon Labs 文章制作类似 I’m Upping My P(doom) 的动画，配乐与时长先讨论。','前面要先交代背景，让没听过这个 benchmark 的人能看懂。','以 Astra 如何在售货机测评里赚到 10 的多少次方为题。','加入中文 TTS，并参考橘鸦 Juya 最新一期早报的讲述节奏。','本地四个女声试听后选择 ② Serena，旁白加速到 1.2 倍。','可以，就按现在这个配音和音乐，把两分十秒的完整版做出来吧。'],title,model:'Codex GPT-6 / '+plan.repo,method:'CoreGraphics, 264 beats at 122 BPM. MLX Qwen3-TTS Serena, Mandarin, atempo 1.2, music ducking, stereo AAC.',renderer:{...m.renderer,sha256:hash(entry),files:{[entry]:hash(entry)}},settings,inputs,data,data_hashes:Object.fromEntries(Object.entries(data).map(([k,v])=>[k,hash(v)])),variants:[{id:'full',label:'2 分 10 秒完整版 · Serena 1.2×',generation_id,description:'测试规则、首笔钻石交易、需求模拟与随机波动、价格实验、6.2 及 6.3 的最终成绩、测评停用。',known_issues:[],output:null}],rights:{status:'TBD',music:'Kevin MacLeod, Voxel Revolution. CC BY 4.0, full recording with gain and dialogue ducking.'},validation:{}});
fs.writeFileSync('manifest.json',JSON.stringify(m,null,2)+'\n');
