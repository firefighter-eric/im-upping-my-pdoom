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
import {events,beatFrame,fps,frames,takeoff,duration} from './timeline.mjs';
import {isolateAt,swaps,revealAt,bankOut,exposureSamples,shutterFraction} from './camera.mjs';
import {audio, engine as engineOrigin, music, musicSha256, mix} from './soundtrack.mjs';

const directory = path.resolve(import.meta.dirname, '..');
const project = path.resolve(directory, '../..');
const slug = path.basename(project), version = path.basename(directory);
const local = file => inside(directory, file);
const source = file => inside(project, file);
const now = () => new Date().toISOString();
const run = (tool, args) => execFileSync(tool, args, {cwd: ROOT, encoding: 'utf8'}).trim();
const settings = {
  width: 720, height: 1280, fps, duration_seconds: duration, target_frames: frames,
  source_frames: [0,frames], fixed_view_frames: [0,beatFrame(0)], music_start_frame: beatFrame(0), source_version: 'v001.10',
  shot_count: 1, camera: 'continuous-3d',
  music: {bpm:mix.bpm,events,source_rate:1,fade_seconds:mix.fade_out_seconds},
  visibility: {wide_to_single_s:[takeoff,isolateAt],actor_id:[41,42,44],first_frame:[0,...swaps.map(t=>Math.ceil(t*fps))],
    hidden_from:['primary','secondary','shadows','plume','local-light'],
    parked_booster_restore_frame:Math.ceil(revealAt*fps),complete_dual_view_from_s:beatFrame(96)/fps,
    foreground_bank_masked_from_clock:bankOut},
  catches:[{vehicle:'super-heavy-b23',tower:2,frame:beatFrame(40)},{vehicle:'starship-s43',tower:1,frame:beatFrame(80)}],
  final_view:{close_axis:'starship-s43',offset_m:[510,-145,42],vertical_half_angle_tangent:.212},
  relief: {tile_bevels:true,ring_crowns:true,ascent_frost:'bonded, spatially varying ice and wet steel',service_panels:true,pipe_brackets:true,ship_saddle_clearance:true},
  atmosphere: {method:'advected volume fields, local ray integration',launch_nozzles:33,
    advection:'integrated local velocity per actor, trapezoidal with subframe interpolation',
    cloud_layout:'world-space falloff near flight paths in density and light volumes',
    depth_strata:4*exposureSamples,plume_samples_max:36,slipstream_samples:26,coastal_mist_samples:22,ground_wash_samples_max:32,
    heat_refraction:'depth-tested background rays',pad_wash:'both catch sites',noise_seed:4126737},
  lighting: {individual_jets:true,linear_bloom_radii_px:[4.2,16,49,126],emitter_visibility:'shadow rays',solar_beams:'single scattering in local mist',
    environment:'curved high cloud layer and coastal reflections'},
  encoding: {codec:'libx264',crf:12,preset:'medium',gop:90,seek_point_s:36,audio:'copy'},
  sampling: {scope: 'all-frames', mode: 'fixed', spacing: 'uniform', samples: exposureSamples, shutter_fraction: shutterFraction},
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
  assert.equal(parent.variants[0].generation_id,'STARSHIP_FPV_V001_R010_001');
  assert.equal(parent.variants[0].output.sha256,'08918bd9e839cadb92465dbc90492901188bb542f61250704ea081b877b5423a');
  assert.equal(await hash(source(path.join('versions',parent.version,parent.variants[0].output.path))),
    parent.variants[0].output.sha256);
  assert.equal(parent.settings.sampling.samples,7);
  assert.equal(settings.sampling.samples,13);
  for (const k of ['width','height','fps','target_frames','music','catches','final_view','source_frames','relief'])
    assert.deepEqual(settings[k],parent.settings[k]);
  for (const file of ['flight16/tracks.json','flight16/motion.ts','flight16/flight16-layout.json','flight16/exhaust.glsl','flight16/air.glsl',
    'flight16/material.glsl','site.mjs','relief.mjs','timeline.mjs','trajectory.mjs','tower.h','tower.metal','scene.metal','nozzles.metal','plumes.mjs']) {
    const key='production_'+file.replace(/[^a-z0-9]+/gi,'_');
    assert.equal(await hash(local('production/'+file)),parent.data_hashes[key]);
  }
  for (const [key, id] of [['audio','STARSHIP_FPV_AUDIO_V010'],['music','STARSHIP_FPV_MUSIC_V002']]) {
    const {path, sha256} = metadata.sources.find(s => s.id === id);
    inputs[key] = {source_id: id, path, sha256};
  }
  assert.deepEqual(inputs,parent.inputs);
  assert.equal(inputs.audio.source_id, 'STARSHIP_FPV_AUDIO_V010');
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

  assert.equal(audio, 'sources/audio/score-v008.m4a');
  assert.deepEqual(mix.music_range_seconds, [takeoff, settings.duration_seconds]);
  assert.equal(inputs.audio.path, audio);
  const master = await fingerprint(source(audio));
  assert.equal(master.sha256, '72532136cac1c8a2ca43eb0805e6e710dee085a11fb16682151b98bc63d440fc');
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
  assert.equal(version, 'v001.11');
  const {manifest: old, metadata} = await loadVersion(slug, version);
  assert.equal(old.parent_version, 'v001.10');
  assert(old.status === 'draft' && old.variants.length === 1 && !old.variants[0].output);
  assert.equal(old.variants[0].generation_id, 'STARSHIP_FPV_V001_R011_001');
  const {inputs} = await inventory(metadata);
  const entry = 'production/render.mjs', sha256 = await hash(local(entry));
  const draft = {
    ...old,
    request: ['修复二级降落时的空间闪烁和抖动，同时排查全片。',
      '开头五秒保留原版轰鸣和全景，第五秒音乐进入并开始连续推近。',
      '加强焰芯、尾焰、气流、大气泛光和发射时的一级材质。',
      '一镜到底。跟组合体上升，跟一级回塔，镜头独自爬升找二级，再跟二级回塔。',
      '拉近后一次只跟一枚。拉远看到双塔各自夹住的飞行器，结尾音乐卡点。',
      '保留原工程和前版成片。本轮只做竖屏预览，暂缓 4K。'],
    model: '3d-studio / starship-flight-16 GLB', method: 'Metal multi-bounce path tracing + FFmpeg',
    source_usage: {
      reference: '原片提供引擎声和开场构图参考，全片画面由三维几何重新计算。',
      engine: '前五秒以原片轰鸣为主，音乐切入时降低并收窄引擎频段，按飞行阶段调整。',
      route: '沿用 v001.10 的飞行、相机、捕获和节拍。围绕组合体上升，一级停在二号塔，镜头独自升高接住二级，随它转向一号塔。二级落稳后绕塔后撤，左侧出现一级。',
      air: '调整高云在世界坐标中的分布，保留海雾和尾流。沿各级飞行姿态逐段积分气流，分层采样大气。固定岸边前景在机位越过后退出场景。',
      towers: '按原始布局保留两座塔。为改造中的一号塔加装一套独立捕获机构，属于影片设定。',
      music: '《清明上河图》DJ 版的第一拍在第 300 帧进入。按原速听完乐句，落在第 3430 帧附近的重拍上，最后约 0.73 秒保留原曲余响。'
    },
    renderer: {...old.renderer, path: entry, sha256, files: {[entry]: sha256}},
    treatment_sha256: await hash(local('TREATMENT.md')),
    settings, inputs, ...await dependencies(entry),
    variants: [{...old.variants[0], label: '穿云逐焰 · 稳定版', description: '连续绕飞两级，穿过海岸薄云，跟拍两次回收。改善下降时的遮挡、水汽连续性和远景闪动。双塔同框时随末拍停稳。'}]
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
    assert.deepEqual(log.route.events,settings.music.events);
    assert.deepEqual(log.route.visibility.fade_seconds,settings.visibility.wide_to_single_s);
    assert.deepEqual(log.route.visibility.handoffs.map(r=>r.first_frame),settings.visibility.first_frame.slice(1));
    assert.equal(log.route.visibility.restore_behind_frame,settings.visibility.parked_booster_restore_frame);
    assert.equal(log.route.visibility.both_in_frame_from_s,settings.visibility.complete_dual_view_from_s);
    assert.deepEqual(log.route.dockings.map(({stage,tower,frame})=>({vehicle:stage,tower,frame})),settings.catches);
    assert.deepEqual(log.route.final_view,settings.final_view);
    assert.equal(log.route.ordered_samples,settings.target_frames*settings.sampling.samples);
    assert.equal(log.route.air.shutter_intervals,log.route.ordered_samples-3);
    log.preflight = 'passed';
    await saveJson(record, log);
    execFileSync(process.execPath, [local(m.renderer.path), partial], {cwd: ROOT, stdio: 'inherit'});
    log.contacts = await readJson(path.join(ROOT,'.cache',slug,version,'contact-check.json'));
    assert.equal(log.contacts.contacts.length,4);
    assert(log.contacts.contacts.every(row=>row.penetration_over_1mm===0 && row.within_1mm>1000));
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
