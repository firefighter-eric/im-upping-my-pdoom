import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {randomUUID} from 'node:crypto';
import {existsSync,readFileSync} from 'node:fs';
import {mkdir, readdir, rename, unlink, writeFile} from 'node:fs/promises';
import path from 'node:path';
import {ROOT, inside, loadVersion, outputIdentity, readJson, saveJson} from '../../../../../scripts/project.mjs';
import {fingerprint, hash} from '../../../../../scripts/files.mjs';
import {sourceAudio, inspectVideo} from '../../../../../scripts/media.mjs';
import {rendererFiles} from '../../../../../scripts/renderer.mjs';
import {width,height,preroll,encoding,audio,sourceHash,referenceHash,parentHash,visualHash,audioID,packetHash} from './score.mjs';
import {fps,frames,duration,events} from './timeline.mjs';
import {assets,lab} from './build.mjs';
import {timing} from './timing.mjs';

const directory = path.resolve(import.meta.dirname, '..');
const project = path.resolve(directory, '../..');
const slug = path.basename(project), version = path.basename(directory);
const local = file => inside(directory, file);
const source = file => inside(project, file);
const now = () => new Date().toISOString();
const run = (tool, args) => execFileSync(tool, args, {cwd: ROOT, encoding: 'utf8'}).trim();
const full=(await loadVersion(slug,'v001.12')).manifest.settings;
const settings={
  width,height,fps,duration_seconds:duration,target_frames:frames,
  source_version:'v001.11',reference_version:'v001.12',renderer_version:'v001.14',
  source_frames:[[0,frames]],shot_count:1,camera:full.camera,
  fixed_view_frames:full.fixed_view_frames,music_start_frame:full.music_start_frame,
  music:full.music,catches:full.catches,final_view:full.final_view,sound:full.sound,
  hybrid:{
    input_width:width,input_height:height,
    site_shadow:'4 stratified disc rays on the low vehicle, composited outside the denoiser',
    detail:'per-material guide masks and depth-aware foreground shutter',sea_mist_steps:16,slipstream_steps:20,
    output_width:width,output_height:height,device_api:'Metal + MTLFXTemporalDenoisedScaler',
    geometry:'indexed rasterization of the active vehicle, ray query for the site and parked vehicle',
    lighting:'traced solar and nozzle shadows, short-range occlusion, selective one-bounce reflections',
    atmosphere:'depth-clipped density integration, hot gas refraction, high cloud and coastal volumes',
    moving_probe:[576,288],material_footprint_height:3840,shutter_max_taps:25,shutter_motion_cap_px:96,cloud_grid:[320,384,152],pad_grid:[80,96,38],noise_seed:4126737,
    native_motion:'previous material point minus current, pixels, including both arm pivots',
    temporal:'Halton(2,3), 32 phases, reversed depth, per-pixel masks, reset on initial frame and subject transitions',
    pre_roll_frames:preroll,frame_generation:false,shutter:'centered velocity filter at 180 degrees',
    lens:'v001.11 HDR highlight pyramid, lens distortion, grain and shoulder'},
  sampling:{samples:1,mode:'center of the original 13-step shutter, jittered spatial sample'},
  encoding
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
  const hd=(await loadVersion(slug,settings.renderer_version)).manifest;
  const previous=hd.variants[0].output;
  assert.equal(previous.sha256,parentHash);
  const previousFile=source(path.join('versions',hd.version,previous.path));
  assert.equal(await hash(previousFile),parentHash);
  assert.deepEqual([previous.width,previous.height,previous.frame_count,previous.frame_rate],
    [width/2,height/2,frames,'60/1']);
  assert.deepEqual(sourceAudio(previousFile,settings),{packetHash,duration});
  for(const k of ['music','camera','catches','fixed_view_frames','final_view','sound','music_start_frame'])
    assert.deepEqual(settings[k],hd.settings[k]);
  assert.equal(parent.settings.sampling.samples,13);
  assert.equal(full.target_frames,frames);
  assert.deepEqual(full.music.events,events);
  assert.equal(full.sound.source,audioID);
  assert.equal(full.sound.duration_seconds,duration);
  for(const file of ['flight16/tracks.json','flight16/motion.ts','flight16/flight16-layout.json',
      'flight16/exhaust.glsl','flight16/air.glsl','flight16/material.glsl','site.mjs','relief.mjs',
      'timeline.mjs','trajectory.mjs','camera.mjs','advection.mjs','scene.metal','plumes.mjs','nozzles.metal']){
    const key='production_'+file.replace(/[^a-z0-9]+/gi,'_');
    assert.equal(await hash(local('production/'+file)),parent.data_hashes[key],file);
  }
  const inputs=structuredClone(parent.inputs);
  delete inputs.parent_mix;
  inputs.audio=current.inputs.audio;
  assert.deepEqual(inputs.audio,{source_id:audioID,path:audio,sha256:sourceHash});
  assert.deepEqual(inputs,hd.inputs);
  const item=metadata.sources.find(s=>s.id===audioID);
  assert.equal(item.rights.status,'TBD');
  assert.equal(item.audio_packet_hash,packetHash);
  assert.deepEqual(sourceAudio(source(audio),settings),{packetHash,duration});
  assert.deepEqual(sourceAudio(source(path.join('versions',current.version,current.variants[0].output.path)),settings),
    {packetHash,duration});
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

async function visibility(){
  const file=local('runs/visibility.csv');
  const [header,...rows]=readFileSync(file,'utf8').trim().split(/\r?\n/);
  assert(header.startsWith('source_frame,union,coverage_delta'));
  assert.equal(rows.length,17);
  const checks=rows.map(row=>row.split(',').map(Number));
  assert.deepEqual(checks.map(v=>v[0]),[120,300,640,893,1150,1315,1552,2219,2340,2488,2545,2739,2740,2804,3305,3430,3473]);
  for(const c of checks)assert(c.length===8 && c[1]>0 && c[5]===0 && c[6]===0 && c[7]===0);
  return {path:'runs/visibility.csv',sha256:await hash(file),sampled:checks.length,
    shader:await hash(path.join(lab,'hybrid.metal')),binary:await hash(path.join(lab,'chase'))};
}

async function prepare(){
  assert.equal(slug,'starship-fpv');
  assert.equal(version,'v001.15');
  const {manifest:old,metadata}=await loadVersion(slug,version);
  assert.equal(old.parent_version,settings.renderer_version);
  assert(old.status==='draft' && old.variants.length===1 && old.variants.every(v=>!v.output));
  assert.equal(old.variants[0].generation_id,'STARSHIP_FPV_V001_R015_001');
  const {inputs}=await inventory(metadata);
  await visibility();
  const route=JSON.parse(run(process.execPath,[local('production/route-check.mjs')]));
  assert.deepEqual(route.events,events);
  assert.equal(route.ordered_samples,frames*13);
  assets();
  const entry='production/render.mjs',sha256=await hash(local(entry));
  const draft={
    ...old,request:['这么快啊，那就直接用 MetalFX 原生画质档渲染一版 4K 60 帧的完整版给我看看，音乐和空间音效还是用之前的。'],
    model:'3d-studio / starship-flight-16 GLB',
    method:'Native Metal rasterization, hardware ray tracing, MetalFX 1:1 temporal denoising and FFmpeg',
    source_usage:{
      reference:'原生 4K 重新绘制三维场景，沿用 v001.14 的完整机位与时间线，校验 v001.12 和 v001.14 的音轨。',
      route:'v001.11 的 3474 帧连续机位，前 5 秒为全景，保持两次回收和末尾双塔的时刻。',
      towers:'保留双塔创作设定和两组独立夹臂的原始动画。',
      music:'完整复制 v001.12 的立体声空间混音，保留全部音乐、发射轰鸣、远近变化和尾奏。'},
    renderer:{...old.renderer,path:entry,sha256,files:{[entry]:sha256}},
    treatment_sha256:await hash(local('TREATMENT.md')),settings,inputs,...await dependencies(entry),
    variants:[{...old.variants[0],id:'native4k',label:'追焰 · MetalFX 原生 4K60',
      description:'57.90 秒竖屏一镜到底。原生 2160 × 3840 混合光追与时序降噪，完整保留上版音乐和空间音效。'}]
  };
  await saveJson(local('manifest.json'),draft);
  console.log('Prepared',version,Object.keys(inputs).length,'inputs and',Object.keys(draft.data).length,'dependencies');
}

async function render() {
  const v = await loadVersion(slug, version), m = v.manifest;
  assert(m.status==='draft' && m.variants.length===1 && m.variants.every(v=>!v.output));
  const targets=m.variants.map(variant=>{
    const output=outputIdentity(m,variant);
    const dest=local(output.path),partial=dest+'.partial.mp4';
    assert(!existsSync(dest) && !existsSync(partial),'Output or partial file already exists');
    return {variant,output,dest,partial};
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
    const ref=await readJson(source('versions/v001.13/runs/reference-timing.json'));
    assert.equal(ref.status,'completed');
    log.reference={visual:visualHash,native_hd:parentHash,full_mix_film:referenceHash,source_packets:packetHash};
    log.visibility=await visibility();
    log.scene_cache=path.relative(ROOT,assets());
    const upstream=(await loadVersion(slug,settings.source_version)).manifest;
    log.route=JSON.parse(run(process.execPath,[local('production/route-check.mjs')]));
    assert.deepEqual(log.route.events,upstream.settings.music.events);
    assert.equal(log.route.ordered_samples,3474*13);
    log.preflight='passed';
    await saveJson(record,log);
    execFileSync(process.execPath,[local(m.renderer.path),'--capture',...targets.map(t=>t.partial)],
                 {cwd:ROOT,stdio:'inherit'});
    log.timings={};
    for(const {variant,output,partial} of targets){
      const stamp=await readJson(local('runs/native-timing.json'));
      assert.equal(stamp.hashes.cues,ref.hashes.cues);
      assert.equal(stamp.hashes.timings,await hash(local('runs/native-times.csv')));
      assert.equal(stamp.variant,variant.id);
      assert.deepEqual([stamp.settings.input_width,stamp.settings.input_height],[width,height]);
      assert.deepEqual(stamp.summary,timing(local('runs/native-times.csv')));
      assert.equal(stamp.hashes.shader,log.visibility.shader);
      assert.equal(stamp.hashes.coast,ref.hashes.coast);
      assert.equal(stamp.hashes.volume,ref.hashes.volume);
      log.timings[variant.id]=stamp;
      const {video,report}=inspectVideo(partial,settings,sound);
      assert.equal(video.codec_name,'h264');
      assert.deepEqual([video.pix_fmt,video.color_range,video.color_space],['yuv420p','tv','bt709']);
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
