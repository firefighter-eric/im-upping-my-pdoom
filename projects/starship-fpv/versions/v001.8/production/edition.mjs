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
import {audio, engine as engineOrigin, music, musicSha256, mix} from './score.mjs';

const directory = path.resolve(import.meta.dirname, '..');
const project = path.resolve(directory, '../..');
const slug = path.basename(project), version = path.basename(directory);
const local = file => inside(directory, file);
const source = file => inside(project, file);
const now = () => new Date().toISOString();
const run = (tool, args) => execFileSync(tool, args, {cwd: ROOT, encoding: 'utf8'}).trim();
const settings = {
  width: 720, height: 1280, fps: 60, duration_seconds: 46, target_frames: 2760,
  source_frames: [0,2760], fixed_view_frames: [0,180], music_start_frame: 180, source_version: 'v001.7',
  shot_count: 1, camera: 'continuous-3d',
  visibility: {wide_to_single_s:[3,3.88],actor_id:[41,42,44],first_frame:[0,830,1710],
    hidden_from:['primary','secondary','shadows','plume','local-light']},
  relief: {tile_bevels:true,ring_crowns:true,service_panels:true,pipe_brackets:true},
  lighting: {individual_jets:true,emitter_visibility:'shadow rays',solar_beams:'single scattering in local mist'},
  encoding: {codec:'libx264',crf:12,preset:'medium',gop:90,audio:'copy'},
  sampling: {scope: 'all-frames', mode: 'fixed', spacing: 'uniform', samples: 7, shutter_fraction: 0.42},
  path_tracing: {camera_rays_per_shutter: 4, hero_paths_per_camera_hit: 3, other_paths_per_camera_hit: 1, max_bounces: 4,
    geometry: 'full-resolution TLAS + local surface geometry', sun: 'disk NEE', denoise: 'indirect-only spatial 2-pass with albedo guide'}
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
  const parent = (await loadVersion(slug, settings.source_version)).manifest;
  const inputs = structuredClone(parent.inputs);
  assert.equal(parent.status,'review');
  assert.equal(parent.variants[0].output.sha256,'e7696b55b08651141c55f2883f00a59851f38dbe1749d823a9a7cb162b06f732');
  assert.deepEqual(settings.sampling,parent.settings.sampling);
  for (const file of ['flight16/tracks.json','flight16/motion.ts','flight16/flight16-layout.json','score.mjs']) {
    const key='production_'+file.replace(/[^a-z0-9]+/gi,'_');
    assert.equal(await hash(local('production/'+file)),parent.data_hashes[key]);
  }
  for (const [key, id] of [['audio','STARSHIP_FPV_AUDIO_V007'],['music','STARSHIP_FPV_MUSIC_V002']]) {
    const {path, sha256} = metadata.sources.find(s => s.id === id);
    inputs[key] = {source_id: id, path, sha256};
  }
  assert.equal(inputs.audio.source_id, 'STARSHIP_FPV_AUDIO_V007');
  assert.equal(inputs.music.path, music);
  assert.equal(inputs.music.sha256, musicSha256);
  assert.equal(inputs.reference.path, engineOrigin);
  assert.equal(inputs.engine.source_id, 'STARSHIP_FPV_AUDIO_V002');
  for (const input of Object.values(inputs)) {
    const item = metadata.sources.find(s => s.id === input.source_id);
    assert(item && item.path === input.path && item.sha256 === input.sha256, input.source_id);
    assert.deepEqual(await fingerprint(source(input.path)), {sha256: input.sha256, size_bytes: item.size_bytes});
  }
  // The short engine excerpt remains an inherited reference, not the new mix source.
  const engine = metadata.sources.find(s => s.id === inputs.engine.source_id);
  assert.equal(sourceAudio(source(engine.path), {fps: 30, target_frames: 720}).packetHash, engine.audio_packet_hash);
  const upstream = await readJson(source(inputs.provenance_3d_studio_json.path));
  assert.equal(inputs.reference.sha256, upstream.sha256);
  assert.equal(await hash(local('production/flight16/tracks.json')), upstream.inputs['src/animation/flight16/tracks.json']);

  assert.equal(audio, 'sources/audio/score-v005.m4a');
  assert.deepEqual(mix.music_range_seconds, [3, settings.duration_seconds]);
  assert.equal(inputs.audio.path, audio);
  const master = await fingerprint(source(audio));
  assert.equal(master.sha256, '7ffcef6db9b4c56c73c6c75755ce152a61f53be2990d4812f88ae78c965f85a1');
  const sound = sourceAudio(source(audio), settings);
  assert.equal(sound.duration, settings.duration_seconds);
  const [stream] = JSON.parse(run('ffprobe', ['-v', 'error', '-show_streams', '-of', 'json', source(audio)])).streams;
  assert.deepEqual([stream.profile, stream.sample_rate, stream.channels], ['LC', '48000', 2]);
  const score = metadata.sources.find(s => s.id === inputs.audio.source_id);
  assert.deepEqual(score.parameters, mix);
  assert.equal(sound.packetHash, score.audio_packet_hash);
  return {sources: metadata.sources, inputs};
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

async function prepare() {
  assert.equal(slug, 'starship-fpv');
  assert.equal(version, 'v001.8');
  const {manifest: old, metadata} = await loadVersion(slug, version);
  assert.equal(old.parent_version, 'v001.7');
  assert(old.status === 'draft' && old.variants.length === 1 && !old.variants[0].output);
  assert.equal(old.variants[0].generation_id, 'STARSHIP_FPV_V001_R008_001');
  const {inputs} = await inventory(metadata);
  const entry = 'production/render.mjs', sha256 = await hash(local(entry));
  const draft = {
    ...old,
    request: ['只在开场全景显示所有火箭。推进后每次只看一枚，继续一镜到底。',
      '增加近景实体细节、喷口光锥和追踪光影。沿用原版轰鸣与第 3 秒的音乐切入。',
      '本轮沿用竖屏预览规格。待后续修改定稿再做 4K。'],
    model: '3d-studio / starship-flight-16 GLB', method: 'Metal multi-bounce path tracing + FFmpeg',
    source_usage: {
      reference: '原片提供引擎声和开场构图参考，全片画面由三维几何重新计算。',
      engine: '前三秒以原片轰鸣为主，音乐切入时降低并收窄引擎频段，按飞行阶段调整。',
      route: '三次环绕和两次回塔沿用 v001.7。只调整上升与一级返航之间的运镜，两次都在主体出画后交接。',
      music: '《清明上河图》DJ 版的第一拍在第 180 帧进入，原速连续使用 43 秒。'
    },
    renderer: {...old.renderer, path: entry, sha256, files: {[entry]: sha256}},
    treatment_sha256: await hash(local('TREATMENT.md')),
    settings, inputs, ...await dependencies(entry),
    variants: [{...old.variants[0], label: '单枚跟拍 · 近景细化', description: '开场多重曝光，随后只保留当前飞行器。三次环绕、双回收，全程一镜到底。'}]
  };
  await saveJson(local('manifest.json'), draft);
  console.log('Prepared', version, Object.keys(inputs).length, 'inputs and', Object.keys(draft.data).length, 'dependencies');
}

async function render() {
  const v = await loadVersion(slug, version), m = v.manifest;
  assert(m.status === 'draft' && m.variants.length === 1 && !m.variants[0].output);
  const variant = m.variants[0], output = outputIdentity(m, variant);
  const dest = local(output.path), partial = dest + '.partial.mp4';
  assert(!existsSync(dest) && !existsSync(partial), 'Output or partial file already exists');
  const log = {
    id: 'RUN_' + randomUUID(), status: 'running', purpose: 'full-render', started_at: now(),
    project_id: m.project_id, version, variants: [variant.id], generation_id: output.id,
    request: m.request, settings: m.settings, inputs: m.inputs, audio_sha256: m.inputs.audio.sha256,
    treatment_sha256: m.treatment_sha256, renderer_sha256: m.renderer.sha256,
    renderer_files: m.renderer.files, data_hashes: m.data_hashes, outputs: []
  };
  const record = local('runs/' + log.id + '.json');
  await mkdir(path.dirname(dest), {recursive: true});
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
    log.route = JSON.parse(run(process.execPath,[local('production/route-check.mjs')]));
    assert.deepEqual(log.route.visibility.fade_seconds,settings.visibility.wide_to_single_s);
    assert.deepEqual(log.route.visibility.handoffs.map(r=>r.first_frame),settings.visibility.first_frame.slice(1));
    assert.equal(log.route.ordered_samples,settings.target_frames*settings.sampling.samples);
    log.preflight = 'passed';
    await saveJson(record, log);
    execFileSync(process.execPath, [local(m.renderer.path), partial], {cwd: ROOT, stdio: 'inherit'});
    const {video, report} = inspectVideo(partial, settings, sound);
    assert.equal(video.codec_name, 'h264');
    const track = report.streams.find(s => s.codec_type === 'audio');
    assert.equal(track.codec_name, 'aac');
    assert.equal(Number(track.duration), sound.duration);
    run('ffmpeg', ['-v', 'error', '-xerror', '-i', partial, '-f', 'null', '-']);
    const evidence = await fingerprint(partial);
    await rename(partial, dest);
    log.outputs.push({variant: variant.id, generation_id: output.id, path: output.path, ...evidence,
      audio_packet_hash: sound.packetHash, full_decode: 'passed'});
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
