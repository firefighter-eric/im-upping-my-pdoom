import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {randomUUID} from 'node:crypto';
import {existsSync} from 'node:fs';
import {mkdir, readdir, rename, unlink, writeFile} from 'node:fs/promises';
import path from 'node:path';
import {ROOT, inside, loadVersion, outputIdentity, readJson, saveJson} from '../../../../../scripts/project.mjs';
import {fingerprint, hash} from '../../../../../scripts/files.mjs';
import {sourceAudio, inspectVideo} from '../../../../../scripts/media.mjs';
import {rendererFiles} from '../../../../../scripts/renderer.mjs';
import {regions,sourceFrames,audio,sourceHash,referenceHash,visualHash,audioID,mix} from './score.mjs';
import {assets} from './build.mjs';
import {timing} from './timing.mjs';

const directory = path.resolve(import.meta.dirname, '..');
const project = path.resolve(directory, '../..');
const slug = path.basename(project), version = path.basename(directory);
const local = file => inside(directory, file);
const source = file => inside(project, file);
const now = () => new Date().toISOString();
const run = (tool, args) => execFileSync(tool, args, {cwd: ROOT, encoding: 'utf8'}).trim();
const inputWidth=720;
const settings={
  width:720,height:1280,fps:60,duration_seconds:6,target_frames:360,
  source_version:'v001.11',reference_version:'v001.12',source_frames:regions,shot_count:3,
  camera:'original frame centers from v001.11, no interpolation at cuts',
  music:mix,hybrid:{
    input_width:inputWidth,input_height:inputWidth*16/9,presets:{preview:[720,1280],speed:[540,960]},
    site_shadow:'4 stratified disc rays on the low vehicle, composited outside the denoiser',
    detail:'per-material guide masks and depth-aware foreground shutter',sea_mist_steps:16,slipstream_steps:20,
    output_width:720,output_height:1280,device_api:'Metal + MTLFXTemporalDenoisedScaler',
    geometry:'indexed rasterization of the active vehicle, ray query for the site and parked vehicle',
    lighting:'traced solar and nozzle shadows, short-range occlusion, selective one-bounce reflections',
    atmosphere:'depth-clipped density integration, hot gas refraction, high cloud and coastal volumes',
    moving_probe:[192,96],cloud_grid:[320,384,152],pad_grid:[80,96,38],noise_seed:4126737,
    native_motion:'previous material point minus current, pixels, including both arm pivots',
    temporal:'Halton(2,3), 32 phases, reversed depth, per-pixel masks, reset before each preroll',
    pre_roll_frames:16,frame_generation:false,shutter:'centered velocity filter at 180 degrees',
    lens:'v001.11 HDR highlight pyramid, lens distortion, grain and shoulder'},
  sampling:{samples:1,mode:'center of the original 13-step shutter, jittered spatial sample'},
  encoding:{codec:'libx264',crf:12,preset:'medium',gop:60,color:'limited BT.709',audio:'copy'}
};

async function listFiles(base, relative) {
  const files = [];
  for (const item of await readdir(inside(base, relative), {withFileTypes: true})) {
    if (item.name === '.DS_Store' || item.name === '__pycache__') continue;
    const name = path.posix.join(relative, item.name);
    if (item.isDirectory()) files.push(...await listFiles(base, name));
    else {
      assert(item.isFile(), 'Expected an independent local copy of ' + name);
      files.push(name);
    }
  }
  return files.sort();
}

async function inventory(metadata) {
  const parent=(await loadVersion(slug,settings.source_version)).manifest;
  const current=(await loadVersion(slug,settings.reference_version)).manifest;
  for(const [m,expected] of [[parent,visualHash],[current,referenceHash]]){
    const product=m.variants[0].output;
    assert.equal(product.sha256,expected);
    assert.equal(await hash(source(path.join('versions',m.version,product.path))),expected);
    assert.deepEqual([product.width,product.height,product.frame_count,product.frame_rate],[720,1280,3474,'60/1']);
  }
  assert.equal(parent.settings.sampling.samples,13);
  assert.equal(sourceFrames.length,settings.target_frames);
  for(const file of ['flight16/tracks.json','flight16/motion.ts','flight16/flight16-layout.json',
      'flight16/exhaust.glsl','flight16/air.glsl','flight16/material.glsl','site.mjs','relief.mjs',
      'timeline.mjs','trajectory.mjs','camera.mjs','advection.mjs','scene.metal','plumes.mjs','nozzles.metal']){
    const key='production_'+file.replace(/[^a-z0-9]+/gi,'_');
    assert.equal(await hash(local('production/'+file)),parent.data_hashes[key],file);
  }
  const inputs=structuredClone(parent.inputs);
  inputs.parent_mix=current.inputs.audio;
  assert.equal(inputs.parent_mix.sha256,sourceHash);
  const item=metadata.sources.find(s=>s.id===audioID);
  inputs.audio={source_id:item.id,path:item.path,sha256:item.sha256};
  assert.equal(item.path,audio);
  assert.deepEqual(item.parameters,mix);
  assert.equal(item.rights.status,'TBD');
  assert.equal(item.audio_packet_hash,sourceAudio(source(audio),settings).packetHash);
  const cue=await readJson(local('runs/audio.json'));
  assert.equal(cue.code_sha256,await hash(local('production/soundtrack.mjs')));
  assert.equal(cue.configuration_sha256,await hash(local('production/score.mjs')));
  assert.equal(cue.output.sha256,item.sha256);
  for(const input of Object.values(inputs)){
    const record=metadata.sources.find(s=>s.id===input.source_id);
    assert(record && record.path===input.path && record.sha256===input.sha256,input.source_id);
    assert.deepEqual(await fingerprint(source(input.path)),{sha256:input.sha256,size_bytes:record.size_bytes});
  }
  return {sources:metadata.sources,inputs};
}
// Shared registration hashes only the entry point for non-Vite engines.
// Bind all supporting programs, shaders, trajectories and layout data as well.
async function dependencies(entry) {
  const data = {}, data_hashes = {};
  for (const dir of ['production', 'data']) {
    if (!existsSync(local(dir))) continue;
    for (const file of await listFiles(directory, dir)) {
      if (file === entry) continue;
      const key = file.replace(/[^a-z0-9]+/gi, '_');
      assert(!data[key], 'Duplicate dependency key ' + key);
      data[key] = file;
      data_hashes[key] = await hash(local(file));
    }
  }
  return {data, data_hashes};
}

async function prepare(){
  assert.equal(slug,'starship-fpv');
  assert.equal(version,'v001.13');
  const {manifest:old,metadata}=await loadVersion(slug,version);
  assert.equal(old.parent_version,settings.source_version);
  assert(old.status==='draft' && old.variants.length<=2 && old.variants.every(v=>!v.output));
  assert.equal(old.variants[0].generation_id,'STARSHIP_FPV_V001_R013_001');
  const {inputs}=await inventory(metadata);
  const entry='production/render.mjs',sha256=await hash(local(entry));
  const draft={
    ...old,request:['先用 Metal + MetalFX 做一个实时混合光追的版本，和现在的版本对比一下画质和渲染速度，给我看看。'],
    model:'3d-studio / starship-flight-16 GLB',method:'Metal rasterization, hardware ray tracing, MetalFX temporal denoising and upscaling, FFmpeg',
    source_usage:{
      reference:'v001.12 的原画只用于同帧对照。混合渲染器不读取视频。',
      route:'v001.11 原机位。三段各 120 帧，在切换片段之前用原路线预热历史。',
      towers:'保留原片的创作设定和夹臂位置。第二段看二级穿云，第三段看遮挡与接触。',
      music:'原速沿用 v001.12 的空间混音，按相同的样本边界截取。两次切换用极短的淡入淡出，末尾淡出 100 毫秒。'},
    renderer:{...old.renderer,path:entry,sha256,files:{[entry]:sha256}},
    treatment_sha256:await hash(local('TREATMENT.md')),settings,inputs,...await dependencies(entry),
    variants:[{...old.variants[0],label:'追焰 · 实时混合光追试映',
      description:'原生 720 × 1280，经 MetalFX 时序去噪。一级近景、二级穿云、塔臂回收各两秒。'},
      {...old.variants[0],id:'speed',generation_id:'STARSHIP_FPV_V001_R013_002',label:'追焰 · MetalFX 性能档',
       description:'同场景从 540 × 960 重建到 720 × 1280。画面、音轨和帧号与原生档同步。'}]
  };
  await saveJson(local('manifest.json'),draft);
  console.log('Prepared',version,Object.keys(inputs).length,'inputs and',Object.keys(draft.data).length,'dependencies');
}

async function render() {
  const v = await loadVersion(slug, version), m = v.manifest;
  assert(m.status==='draft' && m.variants.length===2 && m.variants.every(v=>!v.output));
  const targets=m.variants.map(variant=>{
    const output=outputIdentity(m,variant);
    const dest=local(output.path),partial=dest+'.partial.mp4';
    assert(!existsSync(dest) && !existsSync(partial),'Output or partial file already exists');
    return {variant,output,dest,partial,key:variant.id==='preview'?'hybrid':'speed'};
  });
  const log = {
    id: 'RUN_' + randomUUID(), status: 'running', purpose: 'full-render', started_at: now(),
    project_id: m.project_id, version, variants: m.variants.map(v=>v.id), generation_ids: m.variants.map(v=>v.generation_id),
    request: m.request, settings: m.settings, inputs: m.inputs, audio_sha256: m.inputs.audio.sha256,
    treatment_sha256: m.treatment_sha256, renderer_sha256: m.renderer.sha256,
    renderer_files: m.renderer.files, data_hashes: m.data_hashes, outputs: []
  };
  const record = local('runs/' + log.id + '.json');
  await mkdir(path.dirname(targets[0].dest), {recursive: true});
  await saveJson(record, log);
  try {
    log.tools = {node: process.version, clang: run('clang++', ['--version']).split('\n')[0],
      ffmpeg: run('ffmpeg', ['-version']).split('\n')[0], ffprobe: run('ffprobe', ['-version']).split('\n')[0]};
    assert.deepEqual(m.settings, settings);
    assert.deepEqual(await inventory(v.metadata), {sources: v.metadata.sources, inputs: m.inputs});
    assert.deepEqual(await rendererFiles(v), log.renderer_files);
    assert.equal(log.renderer_files[m.renderer.path], log.renderer_sha256);
    assert.deepEqual(await dependencies(m.renderer.path), {data: m.data, data_hashes: m.data_hashes});
    assert.equal(await hash(local('TREATMENT.md')), log.treatment_sha256);
    const sound = sourceAudio(source(audio), settings);
    const ref=await readJson(local('runs/reference-timing.json'));
    assert.equal(ref.status,'completed');
    assert.equal(ref.hashes.probe,await hash(local('production/benchmark-reference.mjs')));
    assert.equal(ref.sha256,await hash(local('runs/reference-times.csv')));
    timing(local('runs/reference-times.csv'),1);
    log.reference=ref;
    log.scene_cache=path.relative(ROOT,assets());
    const upstream=(await loadVersion(slug,settings.source_version)).manifest;
    log.route=JSON.parse(run(process.execPath,[local('production/route-check.mjs')]));
    assert.deepEqual(log.route.events,upstream.settings.music.events);
    assert.equal(log.route.ordered_samples,3474*13);
    log.preflight='passed';
    await saveJson(record,log);
    execFileSync(process.execPath,[local(m.renderer.path),'--capture-both',...targets.map(t=>t.partial)],
                 {cwd:ROOT,stdio:'inherit'});
    log.timings={};
    for(const {variant,output,partial,key} of targets){
      const stamp=await readJson(local('runs/'+key+'-timing.json'));
      assert.equal(stamp.hashes.cues,ref.hashes.cues);
      assert.equal(stamp.hashes.timings,await hash(local('runs/'+key+'-times.csv')));
      assert.equal(stamp.variant,variant.id);
      assert.deepEqual([stamp.settings.input_width,stamp.settings.input_height],settings.hybrid.presets[variant.id]);
      timing(local('runs/'+key+'-times.csv'),16);
      log.timings[variant.id]=stamp;
      const {video,report}=inspectVideo(partial,settings,sound);
      assert.equal(video.codec_name,'h264');
      const track=report.streams.find(s=>s.codec_type==='audio');
      assert.equal(track.codec_name,'aac');
      assert.equal(Number(track.duration),sound.duration);
      run('ffmpeg',['-v','error','-xerror','-i',partial,'-f','null','-']);
      log.outputs.push({variant:variant.id,generation_id:output.id,path:output.path,
        ...await fingerprint(partial),audio_packet_hash:sound.packetHash,full_decode:'passed'});
    }
    for(const {partial,dest} of targets)await rename(partial,dest);
    log.status = 'completed';
    console.log(log.outputs);
  } catch (error) {
    log.status = 'failed';
    log.error = error.message.replaceAll(project, '.').replaceAll(ROOT, '<root>');
    throw error;
  } finally {
    log.ended_at = now();
    await saveJson(record, log);
  }
}

const mode = process.argv[2];
assert(process.argv.length === 3 && ['--prepare', '--render'].includes(mode), 'Pass --prepare or --render');
const lock = local('.render.lock');
await writeFile(lock, String(process.pid), {flag: 'wx'});
try {
  await mkdir(local('runs'), {recursive: true});
  const records = await readdir(local('runs'));
  for (const name of records.filter(name => /^RUN_.*\.json$/.test(name))) {
    const record = await readJson(local('runs/' + name));
    assert(record.purpose !== 'full-render', 'A full render has already been recorded');
  }
  if (mode === '--prepare') await prepare();
  else await render();
} finally {
  await unlink(lock);
}
