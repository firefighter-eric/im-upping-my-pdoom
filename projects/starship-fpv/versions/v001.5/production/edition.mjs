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
  shot_count: 1, camera: 'continuous-3d',
  sampling: {scope: 'all-frames', mode: 'fixed', spacing: 'uniform', samples: 7, msaa: 4, shutter_fraction: 0.42},
  // Frame ranges are half-open. Intervals between orbits are continuous transfers.
  fixed_view_frames: [0, 180], music_start_frame: 180, approach_frames: [180, 360],
  surfaces: {visibility_rays: 48, probe_pixels: [512,256], tower_raytracing: true, sun_shadow_px: 4096},
  orbits: [
    {target: 'ascent-1', frames: [360, 750], degrees: 360},
    {target: 'descending-booster', frames: [950, 1340], degrees: 360},
    {target: 'descending-ship', frames: [2130, 2520], degrees: 360}
  ],
  catches: [{target: 'B23', frame: 1382}, {target: 'S43', frame: 2574}],
  catch_rail_height_m: 126.5,
  solo_climb_and_intercept_frames: [1450, 2130],
  exit_frames: [2574, 2760]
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
  const parent = (await loadVersion(slug, 'v001.4')).manifest;
  const inputs = structuredClone(parent.inputs);
  for (const [key, id] of [['audio','STARSHIP_FPV_AUDIO_V005'],['music','STARSHIP_FPV_MUSIC_V002']]) {
    const {path, sha256} = metadata.sources.find(s => s.id === id);
    inputs[key] = {source_id: id, path, sha256};
  }
  assert.equal(inputs.audio.source_id, 'STARSHIP_FPV_AUDIO_V005');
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

  assert.equal(audio, 'sources/audio/score-v003.m4a');
  assert.deepEqual(mix.music_range_seconds, [settings.music_start_frame / settings.fps, settings.duration_seconds]);
  assert.equal(inputs.audio.path, audio);
  const master = await fingerprint(source(audio));
  assert.equal(master.sha256, 'e1509bab79059d2e62e42146aa99b266620771e5e9b9ba904dcde6f281392da5');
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
  assert.equal(version, 'v001.5');
  const {manifest: old, metadata} = await loadVersion(slug, version);
  assert.equal(old.parent_version, 'v001.4');
  assert(old.status === 'draft' && old.variants.length === 1 && !old.variants[0].output);
  assert.equal(old.variants[0].generation_id, 'STARSHIP_FPV_V001_R005_001');
  const {inputs} = await inventory(metadata);
  const entry = 'production/render.mjs', sha256 = await hash(local(entry));
  const draft = {
    ...old,
    request: [
      '从海岸多重曝光远景逐渐飞入，全程一镜到底，依次环绕上升组合体、一级和二级，每次完整绕行 360°。',
      '火箭加速。每圈连续跟拍同一枚箭，靠近后拉远。沿中轴上升，跟一级回收至塔臂。无人机独自冲向高空找到二级，再跟着二级回塔。',
      '增强近景真实感，保留模型，改善金属反射、焊缝、结霜、隔热瓦和塔臂的光影。',
      '使用 BV1bdzEBNEQg 作为 BGM。前 3 秒正常显示，随后无人机运镜和 BGM 同步切入。'
    ],
    model: '3d-studio / starship-flight-16 GLB + LOD', method: 'Metal raster + ray tracing + FFmpeg',
    source_usage: {
      reference: '原片用于构图对照和提取 30 秒引擎声。整段影像由三维场景连续渲染，无原片拼接。',
      engine: '原片引擎声经低通处理，0 至 3 秒单独播放，随音乐切入降低音量。',
      route: '前版手绘路线保留作方向参考，本版按三次环绕、一次单独拉升和两次塔上回收安排镜头。',
      music: '《清明上河图》DJ 版从第 2190 个采样起使用 43 秒，影片 3 秒整进入。'
    },
    renderer: {...old.renderer, path: entry, sha256, files: {[entry]: sha256}},
    treatment_sha256: await hash(local('TREATMENT.md')),
    settings, inputs, ...await dependencies(entry),
    variants: [{...old.variants[0], description: '固定远景 3 秒，《清明上河图》DJ 版随无人机切入。增强钢板反射与热盾细节，连续追拍双回收'}]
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
