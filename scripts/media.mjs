import {execFileSync} from 'node:child_process';

function probe(file, countFrames = false) {
  const flags = countFrames ? ['-count_frames'] : [];
  return JSON.parse(execFileSync('ffprobe',
    ['-v', 'error', ...flags, '-show_streams', '-show_format', '-of', 'json', file],
    {maxBuffer: 1e7}));
}

function audioHash(file) {
  return execFileSync('ffmpeg', ['-v', 'error', '-i', file, '-map', '0:a:0',
    '-c:a', 'copy', '-f', 'hash', '-hash', 'sha256', '-'], {encoding: 'utf8'}).trim();
}

export function sourceAudio(file, settings) {
  const stream = probe(file).streams.find(s => s.codec_type === 'audio');
  const duration = Number(stream?.duration);
  if (stream?.codec_name !== 'aac' || !Number.isFinite(duration) ||
      Math.ceil(duration * settings.fps) !== settings.target_frames) {
    throw Error('Expected a full-length AAC source for ' + file);
  }
  return {duration, packetHash: audioHash(file)};
}

export function inspectVideo(file, settings, audio) {
  const report = probe(file, true);
  const video = report.streams.find(s => s.codec_type === 'video');
  if (!video || video.width !== settings.width || video.height !== settings.height ||
      video.avg_frame_rate !== settings.fps + '/1' || Number(video.nb_read_frames) !== settings.target_frames) {
    throw Error('Video specification mismatch: ' + file);
  }
  if (!Number.isFinite(Number(video.duration)) ||
      Math.abs(Number(video.duration) - audio.duration) >= 1 / settings.fps) {
    throw Error('Picture/source audio duration mismatch: ' + file);
  }
  if (audioHash(file) !== audio.packetHash) throw Error('Audio changed: ' + file);
  return {report, video};
}
