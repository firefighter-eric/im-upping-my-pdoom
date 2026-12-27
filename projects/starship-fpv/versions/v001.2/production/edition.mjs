import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {randomUUID} from 'node:crypto';
import {existsSync} from 'node:fs';
import {mkdir, readFile, readdir, rename, unlink, writeFile} from 'node:fs/promises';
import path from 'node:path';
import YAML from 'yaml';
import {ROOT, inside, loadVersion, outputIdentity, readJson, saveJson} from '../../../../../scripts/project.mjs';
import {fingerprint, hash} from '../../../../../scripts/files.mjs';
import {sourceAudio, inspectVideo} from '../../../../../scripts/media.mjs';
import {rendererFiles} from '../../../../../scripts/renderer.mjs';
import {audio, engine, music, musicSha256, mix} from './score.mjs';

const directory = path.resolve(import.meta.dirname, '..');
const project = path.resolve(directory, '../..');
const slug = path.basename(project), version = path.basename(directory);
const local = file => inside(directory, file);
const source = file => inside(project, file);
const now = () => new Date().toISOString();
const run = (tool, args) => execFileSync(tool, args, {cwd: ROOT, encoding: 'utf8'}).trim();
const original = 'sources/references/flight16-double-catch.mp4';
const route = 'sources/references/fpv-route-v001.png';
const originalManifest = 'sources/provenance/3d-studio.json';
const settings = {
  width: 720, height: 1280, fps: 30, duration_seconds: 24, target_frames: 720,
  shot_count: 1, camera: 'continuous-3d', route_reference: route,
  sampling: {scope: 'all-frames', mode: 'fixed', samples: 13, msaa: 4, shutter_fraction: [0.060, 0.255]}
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

function streams(file) {
  return JSON.parse(run('ffprobe', ['-v', 'error', '-show_streams', '-of', 'json', source(file)])).streams;
}

function verifySound() {
  const [track] = streams(engine);
  assert.deepEqual([track.codec_name, track.profile, track.sample_rate, track.channels],
    ['aac', 'LC', '48000', 2]);
  const sound = sourceAudio(source(engine), settings);
  assert.equal(sound.duration, settings.duration_seconds);
  assert.equal(sound.packetHash, run('ffmpeg', ['-v', 'error', '-i', source(original), '-map', '0:a:0',
    '-t', String(sound.duration), '-c:a', 'copy', '-f', 'hash', '-hash', 'sha256', '-']));
  return sound;
}

async function newModel(name, upstream) {
  const file = 'sources/models/' + name;
  const bytes = await readFile(source(file));
  const asset = {type: 'model', local_only: true, path: file, ...await fingerprint(source(file))};
  if (name.endsWith('.glb')) {
    assert.equal(bytes.toString('ascii', 0, 4), 'glTF');
    assert.equal(bytes.readUInt32LE(4), 2);
    assert.equal(bytes.readUInt32LE(8), bytes.length);
    const origin = 'public/models/' + name;
    assert.equal(asset.sha256, upstream.inputs[origin], name);
    return {...asset, origin, format: 'GLB 2.0', original_film_hash_match: true};
  }
  // 3d-studio/src/animation/flight16/mesh.ts: 8-byte header, packed vertices and uint16 indices.
  assert.equal(asset.sha256, upstream.assets[name], name);
  const vertices = bytes.readUInt32LE(0), indices = bytes.readUInt32LE(4);
  assert(vertices > 0 && vertices <= 65535 && indices > 0 && indices % 3 === 0);
  assert.equal(bytes.length, 8 + 32 * vertices + 2 * indices);
  for (let i = 8 + 32 * vertices; i < bytes.length; i += 2) assert(bytes.readUInt16LE(i) < vertices);
  return {...asset, origin: 'public/videos/flight16/' + name, format: 'Flight 16 LOD, 32-byte vertices, uint16 indices',
    vertices, triangles: indices / 3, original_film_hash_match: true};
}

async function inventory(metadata) {
  // Keep the old sound and all historical identities in the project registry.
  // Only bind sources that belong to this shot to the new manifest.
  const parent = (await loadVersion(slug, 'v001.0')).manifest;
  const {audio: previousAudio, opening: reference, ...shared} = parent.inputs;
  assert.equal(previousAudio.path, 'sources/audio/chase.m4a');
  assert.equal(reference.path, original);
  const inputs = {...shared, reference};
  const sources = [...metadata.sources];
  for (const input of Object.values(inputs)) {
    const registered = sources.find(item => item.id === input.source_id);
    assert.equal(registered.path, input.path);
    assert.equal(registered.sha256, input.sha256);
    assert.deepEqual(await fingerprint(source(input.path)), {sha256: input.sha256, size_bytes: registered.size_bytes});
  }
  const upstream = await readJson(source(originalManifest));
  assert.equal(reference.sha256, upstream.sha256);
  const [video, track] = streams(original);
  assert.deepEqual([video.codec_name, video.width, video.height, video.avg_frame_rate, Number(video.nb_frames),
    track.codec_name, Number(track.sample_rate), track.channels],
    ['h264', upstream.width, upstream.height, upstream.fps + '/1', upstream.frames,
      upstream.audio.codec, upstream.audio.rate, upstream.audio.channels]);
  assert.equal(await hash(local('production/flight16/tracks.json')), upstream.inputs['src/animation/flight16/tracks.json']);

  function bind(key, details, revision = 'v001', identity = key) {
    const id = 'STARSHIP_FPV_' + identity.toUpperCase() + '_' + revision.toUpperCase();
    const item = {id, version: revision, rights: {status: 'TBD'}, ...details};
    const previous = sources.find(s => s.id === id || s.path === item.path);
    if (previous) assert.deepEqual(previous, item);
    else sources.push(item);
    inputs[key] = {source_id: id, path: item.path, sha256: item.sha256};
  }

  const sound = verifySound();
  bind('engine', {path: engine, ...await fingerprint(source(engine)), type: 'source-audio', local_only: true,
    origin: original, format: 'AAC-LC 48 kHz stereo, 0–24 s', audio_packet_hash: sound.packetHash,
    extraction: ['ffmpeg', '-nostdin', '-v', 'error', '-n', '-i', original, '-map', '0:a:0',
      '-t', '24', '-c:a', 'copy', engine]}, 'v002', 'audio');
  const song = await fingerprint(source(music));
  assert.equal(song.sha256, musicSha256);
  const [musicStream] = streams(music);
  assert.deepEqual([musicStream.codec_name, musicStream.profile, musicStream.sample_rate, musicStream.channels],
    ['aac', 'LC', '44100', 2]);
  bind('music', {path: music, ...song, type: 'source-audio', local_only: true,
    origin: 'https://www.bilibili.com/video/BV1afxp6HE79/', uploader: '皓晨音乐',
    title: '八千里路明月照', track_number: 1, format: 'AAC-LC 44.1 kHz stereo',
    duration_seconds: Number(musicStream.duration), extraction: {tool: 'yt-dlp 2026.12.12', format_id: '30280'}});
  const master = await fingerprint(source(audio));
  assert.equal(master.sha256, '62a6ad7bfb73904edbe327004192bbce09837b5c3f47100798892775b5c6760c');
  const score = sourceAudio(source(audio), settings);
  assert.equal(score.duration, settings.duration_seconds);
  const [scoreStream] = streams(audio);
  assert.deepEqual([scoreStream.profile, scoreStream.sample_rate, scoreStream.channels], ['LC', '48000', 2]);
  bind('audio', {path: audio, ...master, type: 'source-audio', local_only: true,
    origin: 'versions/v001.1/production/score.mjs', source_ids: [inputs.music.source_id, inputs.engine.source_id],
    format: 'AAC-LC 48 kHz stereo', duration_seconds: score.duration, audio_packet_hash: score.packetHash,
    tool: 'FFmpeg 8.1.2', parameters: mix, measured: {integrated_lufs: -12.9, true_peak_dbtp: -3.4}}, 'v003');
  for (const name of ['starbase-viewpoint.glb', 'starship-s43.glb', 'stack.bin', 'ship.bin', 'booster.bin']) {
    bind('models_' + name.replace(/[^a-z0-9]+/gi, '_'), await newModel(name, upstream));
  }
  const png = await readFile(source(route));
  assert.equal(png.subarray(0, 16).toString('hex'), '89504e470d0a1a0a0000000d49484452');
  const width = png.readUInt32BE(16), height = png.readUInt32BE(20);
  assert(width > 0 && height > 0);
  bind('route', {path: route, ...await fingerprint(source(route)), type: 'reference-image',
    origin: 'user-provided', format: 'PNG', width, height});
  return {sources, inputs};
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
  assert.equal(version, 'v001.2');
  const {manifest: old, metadata} = await loadVersion(slug, version);
  assert.equal(old.parent_version, 'v001.1');
  assert(old.status === 'draft' && old.variants.length === 1 && !old.variants[0].output);
  assert.equal(old.variants[0].generation_id, 'STARSHIP_FPV_V001_R002_001');
  const {sources, inputs} = await inventory(metadata);
  const previous = (await loadVersion(slug, old.parent_version)).manifest;
  assert.deepEqual(inputs, previous.inputs);
  const entry = 'production/render.mjs', sha256 = await hash(local(entry));
  const draft = {
    ...old,
    request: ['保留《星舰双回收 · 第 16 飞》的三条航迹与海岸远景，让穿越机从远处逐渐飞进去。',
      '沿用户红线从左下进入中央 S 弯，向左绕下后横穿到右侧，盘旋飞向右上方，最后退出回看。具体镜头设计见 TREATMENT.md。',
      '一镜到底，近距离飞行时注意光影。使用用户指定的哔哩哔哩视频 BV1afxp6HE79 第一首《八千里路明月照》配乐。沿用 v001.1 运镜，缩短曝光并加密快门采样。'],
    model: '3d-studio / starship-flight-16 GLB + LOD', method: 'Metal + FFmpeg',
    source_usage: {reference: '原片仅用于构图对照和音频提取。开场复用三维场景，全程由同一台三维摄影机连续渲染，不插入原片画面。', route: '用户红线标注的飞行路线',
      music: '《八千里路明月照》前 24 秒为主，保留低音量引擎声，三次近飞时略微抬升引擎音量。最后一秒整体淡出。'},
    renderer: {...old.renderer, path: entry, sha256, files: {[entry]: sha256}},
    treatment_sha256: await hash(local('TREATMENT.md')),
    settings, inputs, ...await dependencies(entry),
    variants: [{...old.variants[0], description: '三轨远景起飞，沿红线左右穿飞，从右上方退出回看'}]
  };
  const added = sources.slice(metadata.sources.length);
  if (added.length) {
    // Append only. Preserve the original registry bytes, including all previous source records.
    const registry = source('project.yaml');
    const previous = await readFile(registry, 'utf8');
    const suffix = YAML.stringify(added).trimEnd().replace(/^/gm, '  ') + '\n';
    const next = previous + (previous.endsWith('\n') ? '' : '\n') + suffix;
    assert.deepEqual(YAML.parse(next), {...metadata, sources});
    const temp = registry + '.tmp';
    await writeFile(temp, next, {flag: 'wx'});
    await rename(temp, registry);
  }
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
