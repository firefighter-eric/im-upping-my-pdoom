import {createHash} from 'node:crypto';
import {createReadStream} from 'node:fs';

// Keep verification memory bounded even for multi-gigabyte renders.
export async function fingerprint(file) {
  const digest = createHash('sha256');
  const stream = createReadStream(file, {highWaterMark: 1024 * 1024});
  for await (const chunk of stream) digest.update(chunk);
  return {sha256: digest.digest('hex'), size_bytes: stream.bytesRead};
}

export async function hash(file) {
  return (await fingerprint(file)).sha256;
}

export const isMedia = file => /\.(mp4|mov|m4v|mkv|webm|avi|wmv|mpeg|mpg|m4a|wav|mp3|aac|flac|ogg|opus|aif|aiff)$/i.test(file);
