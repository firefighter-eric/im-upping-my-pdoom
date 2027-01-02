// Recompute the original mux digest with a small metadata-only delta.
// All encoded samples are read from the registered master. No media is written.
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {open,readFile} from 'node:fs/promises'

const read = async name => JSON.parse(await readFile(new URL(name,import.meta.url),'utf8'))
const {variants:[variant]} = await read('../manifest.json')
const diff = await read('first-mux-metadata.json')
const quality = await read('../runs/quality.json')
assert.equal(variant.generation_id, diff.generation_id)
assert.equal(variant.output.sha256, diff.master_sha256)
assert.equal(quality.retained_first_mux.sha256, diff.first_sha256)
const file = await open(new URL('../'+variant.output.path, import.meta.url), 'r')
try {
  assert.equal((await file.stat()).size,variant.output.size_bytes)
  const bytes = diff.master_payload_offset
  assert.ok(bytes > 0 && bytes < 1_000_000)
  const header = Buffer.alloc(bytes)
  assert.equal((await file.read(header,0,bytes,0)).bytesRead,bytes)
  assert.equal(header.toString('ascii',bytes-4),'mdat')
  const cut = diff.remove_colr_at
  const span = diff.subtract_from_stco
  assert.equal(header.readUInt32BE(cut),span)
  assert.equal(header.toString('ascii',cut+4,cut+12),'colrnclx')
  const first = Buffer.concat([header.subarray(0,cut),header.subarray(cut+span)])
  assert.equal(first.length,diff.first_payload_offset)
  for (const {offset,count} of diff.stco_tables_after_colr_removal) {
    assert.equal(first.toString('ascii',offset-12,offset-8),'stco')
    assert.equal(first.readUInt32BE(offset-4),count)
    for(let i=0;i<count;i++) {
      const at = offset+4*i
      first.writeUInt32BE(first.readUInt32BE(at)-span,at)
    }
  }
  for (const [at,value] of diff.restore_header_bytes) {
    assert.ok(at>=0 && at<first.length)
    first.writeUInt8(value,at)
  }
  const original = createHash('sha256').update(first)
  const delivered = createHash('sha256').update(header)
  const payload = createHash('sha256')
  let n = 0
  for await (const chunk of file.createReadStream({start:bytes,autoClose:false,highWaterMark:1024*1024})) {
    payload.update(chunk)
    original.update(chunk)
    delivered.update(chunk)
    n += chunk.length
  }
  assert.equal(n,diff.payload_bytes)
  assert.equal(delivered.digest('hex'),variant.output.sha256)
  assert.equal(payload.digest('hex'),diff.payload_sha256)
  assert.equal(original.digest('hex'),quality.retained_first_mux.sha256)
  console.log('Verified both MP4 hashes from the retained master and',n,'shared payload bytes.')
} finally {
  await file.close()
}
