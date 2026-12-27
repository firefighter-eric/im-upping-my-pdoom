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

const directory = path.resolve(import.meta.dirname, '..');
const project = path.resolve(directory, '../..');
const slug = path.basename(project), version = path.basename(directory);
const local = file => inside(directory, file);
const source = file => inside(project, file);
const now = () => new Date().toISOString();
const run = (tool, args) => execFileSync(tool, args, {cwd: ROOT, encoding: 'utf8'}).trim();
const original = 'sources/references/flight16-double-catch.mp4';
const audio = 'sources/audio/chase.m4a';
const originalManifest = 'sources/provenance/3d-studio.json';
const settings = {
  width: 720, height: 1280, fps: 30, duration_seconds: 12.8, target_frames: 384,
  opening_and_transition_frames: 96, fpv_frames: 288,
  sampling: {scope: 'fpv', mode: 'fixed', samples: 4, msaa: 4}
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

async function inventory() {
  const upstream = await readJson(source(originalManifest));
  const sources = [], inputs = {};
  for (const file of await listFiles(project, 'sources')) {
    const key = file === audio ? 'audio' : file === original ? 'opening' :
      file.slice('sources/'.length).replace(/[^a-z0-9]+/gi, '_');
    const id = 'STARSHIP_FPV_' + key.toUpperCase() + '_V001';
    assert(!inputs[key], 'Duplicate source key ' + key);
    const asset = {id, version: 'v001', path: file, rights: {status: 'TBD'}, ...await fingerprint(source(file))};
    if (file === original) {
      assert.equal(asset.sha256, upstream.sha256);
      Object.assign(asset, {type: 'source-video', local_only: true, origin: upstream.file,
        format: 'H.264 1080×1920 30 fps 900 frames + AAC 48 kHz stereo'});
    } else if (file === audio) {
      Object.assign(asset, {type: 'source-audio', local_only: true,
        origin: original, format: 'AAC-LC 48 kHz stereo, 0–12.8 s',
        extraction: ['ffmpeg', '-nostdin', '-v', 'error', '-n', '-i', original, '-map', '0:a:0',
          '-t', '12.8', '-c:a', 'copy', audio]});
    } else if (file.endsWith('.glb')) {
      const origin = 'public/models/' + path.basename(file);
      Object.assign(asset, {type: 'model', local_only: true, format: 'GLB', origin,
        original_film_hash_match: upstream.inputs[origin] ? upstream.inputs[origin] === asset.sha256 : null});
    } else {
      Object.assign(asset, {type: 'provenance', format: path.extname(file).slice(1).toUpperCase(),
        origin: file === originalManifest ? 'public/videos/flight16/manifest.json' : '3d-studio'});
    }
    sources.push(asset);
    inputs[key] = {source_id: id, path: file, sha256: asset.sha256};
  }
  assert(inputs.audio && inputs.opening && sources.some(s => s.type === 'model'));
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
  assert.equal(version, 'v001.0');
  const manifest = local('manifest.json'), registry = source('project.yaml');
  const old = existsSync(manifest) ? await readJson(manifest) : null;
  if (old) assert(old.status === 'draft' && old.variants.every(v => !v.output));
  const {sources, inputs} = await inventory();
  const created_at = old?.created_at ?? now(), rights = {status: 'TBD'};
  const project_id = 'STARSHIP_FPV', title = '追焰 · 星舰第 16 飞';
  const metadata = {schema_version: 1, id: project_id, title, slug, created_at, type: 'code-video',
    origin: {project: '3d-studio', animation: 'starship-flight-16',
      commit: '1b3be9f419a97fc03154311269aeabdd98cfa5de'}, rights, sources};
  const entry = 'production/render.mjs', sha256 = await hash(local(entry));
  const draft = {
    schema_version: 1, project_id, title, version, parent_version: null, created_at, status: 'draft',
    request: ['复用《星舰双回收 · 第 16 飞》的模型、轨迹、烟雾、尾焰与渲染系统，保留原项目和原片。',
      '先放一段渲染视频，再以穿越机视角飞入，制作惊险的试看片段。完整提示词与镜头设计见 TREATMENT.md。'],
    model: '3d-studio / starship-flight-16 GLB', method: 'Metal + FFmpeg',
    renderer: {path: entry, source_directory: 'production', entrypoint: 'node', engine: 'metal',
      sha256, files: {[entry]: sha256}},
    treatment_sha256: await hash(local('TREATMENT.md')),
    settings, inputs, ...await dependencies(entry), rights, validation: {},
    variants: [{id: 'preview', label: '穿越机竖屏预览', generation_id: 'STARSHIP_FPV_V001_R000_001',
      description: '固定海岸镜头转入穿越机近飞', known_issues: [], output: null}]
  };
  if (existsSync(registry)) assert.deepEqual(YAML.parse(await readFile(registry, 'utf8')), metadata);
  else await writeFile(registry, YAML.stringify(metadata), {flag: 'wx'});
  await saveJson(manifest, draft);
  console.log('Prepared', version, sources.length, 'sources and', Object.keys(draft.data).length, 'dependencies');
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
    assert.deepEqual(await inventory(), {sources: v.metadata.sources, inputs: m.inputs});
    assert.deepEqual(await rendererFiles(v), log.renderer_files);
    assert.equal(log.renderer_files[m.renderer.path], log.renderer_sha256);
    assert.deepEqual(await dependencies(m.renderer.path), {data: m.data, data_hashes: m.data_hashes});
    assert.equal(await hash(local('TREATMENT.md')), log.treatment_sha256);
    const sound = sourceAudio(source(audio), settings);
    assert.equal(sound.duration, settings.duration_seconds);
    assert.equal(sound.packetHash, run('ffmpeg', ['-v', 'error', '-i', source(original), '-map', '0:a:0',
      '-t', String(sound.duration), '-c:a', 'copy', '-f', 'hash', '-hash', 'sha256', '-']));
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
