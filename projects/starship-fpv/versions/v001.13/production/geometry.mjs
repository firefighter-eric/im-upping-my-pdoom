// Derived from 3d-studio scripts/flight16/geometry.mjs, revision 1b3be9f.
// The GLBs and assembly layout live in this project. Only derived caches go to out.
import { execFileSync } from 'node:child_process'
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs'
import { resolve } from 'node:path'
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js'
import { Matrix3, Matrix4, Vector3 } from 'three'
import { addRelief } from './relief.mjs'
import { sceneOffset } from './site.mjs'

const out = resolve(process.argv[2] ?? '.cache/starship-fpv/v001.13-assets')
mkdirSync(out, { recursive: true })
const { placements, railHeight } = JSON.parse(readFileSync(new URL('./flight16/flight16-layout.json', import.meta.url)))
const source = file => readFileSync(new URL('../../../sources/models/' + file, import.meta.url))

// 3d-studio src/spacecraft/flight16.ts, inspectFlight16(root, false).
// GLB extras specify the grid fins, guides, frost and retracted quick disconnect.
function inspectionPose(scene) {
  scene.traverse(part => {
    const { hideOnInspection, inspectionOffset, inspectionTurn } = part.userData
    if (hideOnInspection) part.visible = false
    if (inspectionOffset) part.position.add(new Vector3(...inspectionOffset))
    if (inspectionTurn) {
      const [x, y, z] = inspectionTurn
      part.rotateX(x)
      part.rotateY(y)
      part.rotateZ(z)
    }
  })
}

// Decode embedded JPEGs directly, avoiding any browser or external texture lookup.
// RGB stays sRGB. A holds linear roughness resampled from the glTF G channel.
async function writeCoast(parser) {
  const { materials, images, textures } = parser.json
  const pbr = materials.find(m => m.name === 'bc-flats').pbrMetallicRoughness
  const decode = async ({ index }) => {
    const image = images[textures[index].source]
    const input = Buffer.from(await parser.getDependency('bufferView', image.bufferView))
    const pixels = execFileSync('ffmpeg', ['-nostdin', '-v', 'error', '-i', 'pipe:0',
      '-frames:v', '1', '-vf', 'scale=4096:2024:flags=bilinear', '-pix_fmt', 'rgba', '-f', 'rawvideo', 'pipe:1'],
    { input, maxBuffer: 34 * 1024 * 1024 })
    if (pixels.length !== 4096 * 2024 * 4) throw Error('Unexpected coast texture size')
    return pixels
  }
  const albedo = await decode(pbr.baseColorTexture)
  const surface = await decode(pbr.metallicRoughnessTexture)
  for (let i = 0; i < albedo.length; i += 4) albedo[i + 3] = surface[i + 1]
  writeFileSync(resolve(out, 'coast.rgba'), albedo)
}

async function model(id, pose = false, location = placements[id]) {
  const b = source(id + '.glb')
  const loader = new GLTFLoader()
  if (id === 'starbase-coast') {
    loader.register(() => ({ name: 'OfflineCoast', loadTexture: async () => null }))
  }
  const { scene, parser } = await loader.parseAsync(b.buffer.slice(b.byteOffset, b.byteOffset + b.length), '')
  if (id === 'starbase-coast') await writeCoast(parser)
  if (pose) inspectionPose(scene)
  // The stock opaque, stand-off ice shell hides both the actual tangent
  // metal and the raised welds. Use a variable coating on the steel here
  // and leave all other launch hardware (including the grid fins) in pose.
  if (id === 'super-heavy-b23' && !pose) {
    const blanket = scene.getObjectByName('b23-ascent-frost')
    if (!blanket) throw Error('Unexpected B23 launch assembly')
    blanket.visible = false
  }
  const [x, y, z] = location
  scene.position.set(x, z, -y)
  scene.updateMatrixWorld(true)
  return { scene, pose }
}

// Reverse the compact layout of 3d-studio scripts/flight16/lod.mjs. Its first
// six floats are already Z-up metres and normals. The last five channels are
// normalized linear bytes and the final three bytes are padding.
function unpackDistanceMesh(id, label) {
  const packed = source(id + '.bin')
  const nv = packed.readUInt32LE(0), ni = packed.readUInt32LE(4)
  const offset = 8 + 32 * nv
  if (!nv || nv > 65535 || !ni || ni % 3 || packed.length !== offset + 2 * ni)
    throw Error('Invalid Flight 16 distance mesh ' + id)
  const buffer = new ArrayBuffer(8 + 4 * (11 * nv + ni))
  new Uint32Array(buffer, 0, 2).set([nv, ni])
  const vertices = new Float32Array(buffer, 8, 11 * nv)
  const indices = new Uint32Array(buffer, 8 + vertices.byteLength)
  for (let j = 0; j < nv; j++) {
    const pos = 8 + j * 32
    for (let k = 0; k < 6; k++) vertices[j * 11 + k] = packed.readFloatLE(pos + 4 * k)
    for (let k = 0; k < 5; k++) vertices[j * 11 + 6 + k] = packed[pos + 24 + k] / 255
  }
  for (let j = 0; j < ni; j++) {
    const index = packed.readUInt16LE(offset + j * 2)
    if (index >= nv) throw Error('Index outside Flight 16 distance mesh ' + id)
    indices[j] = index
  }
  writeFileSync(resolve(out, label + '.mesh'), Buffer.from(buffer))
  console.log(label, 1, nv, ni / 3)
}

// Sidecar keeps the original geometry and low-detail vertex formats intact.
// These are the authored surface types, including the separate frost shell.
function finish(name) {
  if (/^(steel(-[ABC])?|rim|f16-(blue|dressed)-steel)$/.test(name)) return 1
  if (/^(weld|heat|s43-seam|f16-(tack|heat|edge))$/.test(name)) return 2
  if (/^f16-(rime|thin-ice|fogged-steel)$/.test(name)) return 3
  if (name.startsWith('s43-tile-')) return 4
  if (name === 's43-seal') return 5
  if (/^(s43-(smoked|black)|f16-graphite|carbon(-satin)?)$/.test(name)) return 6
  if (/^(engine-alloy|bell-alloy|titanium)$/.test(name)) return 7
  if (/^sb-(zinc|shoe|rail|cap|warm)$/.test(name)) return 8
  if (/^sb-(primer|flange|cable|black|shadow|rust)$/.test(name)) return 9
  return 0
}

// Return to the Z-up basis of the editable Blender files. Flatten linked meshes once,
// never one copy per time sample. Inputs are rigid static meshes with a PBR material.
async function writeModel(label, contents) {
  const objects = []
  let nv = 0, ni = 0
  for (const piece of contents) {
    const { scene, pose } = await piece
    scene.traverseVisible(obj => {
      if (!obj.isMesh) return
      const { index, attributes } = obj.geometry
      if (!index || index.count % 3 || !attributes.normal || obj.isSkinnedMesh || obj.isInstancedMesh || Array.isArray(obj.material))
        throw Error('Unexpected primitive in ' + obj.name)
      objects.push({ obj, pose })
      nv += attributes.position.count
      ni += index.count
    })
  }
  console.log(label, objects.length, nv, ni / 3)
  const buffer = new ArrayBuffer(8 + 4 * (nv * 11 + ni))
  new Uint32Array(buffer, 0, 2).set([nv, ni])
  const vertices = new Float32Array(buffer, 8, 11 * nv)
  const indices = new Uint32Array(buffer, 8 + vertices.byteLength)
  const m = new Matrix4(), n = new Matrix3(), pos = new Vector3(), normal = new Vector3()
  const families = ['bank', 'terrain'].includes(label) ? null : new Uint8Array(nv)
  let v = 0, t = 0
  for (const { obj, pose } of objects) {
    m.makeRotationX(Math.PI / 2).multiply(obj.matrixWorld)
    n.getNormalMatrix(m)
    const mat = obj.material
    const [r, g, b] = (pose && mat.userData.returnTone) || mat.color.toArray()
    const { attributes: { position: p, normal: a, uv, color }, index } = obj.geometry
    const coast = mat.name === 'bc-flats'
    const saddle = obj.name.startsWith('s43-load-saddle-mesh') && mat.name === 'engine-alloy'
    if (coast && !uv) throw Error('Missing coastline UVs')
    const start = v / 11
    if (families) families.fill(finish(mat.name), start, start + p.count)
    for (let j = 0; j < p.count; j++) {
      pos.fromBufferAttribute(p, j).applyMatrix4(m)
      // Relieve only the two outboard lower corners of the ship's pin
      // brackets. The flat 38.677 m bearing pads and pin axes stay put.
      if (saddle) {
        const z = pos.z - (label === 'stack' ? shipHeight : 0)
        const lip = Math.max(0, Math.min(1, (Math.abs(pos.x) - 4.70) / .054))
        if (z < 38.665) pos.z += lip * (38.665 - z) * .29
      }
      normal.fromBufferAttribute(a, j).applyNormalMatrix(n)
      pos.toArray(vertices, v)
      normal.toArray(vertices, v + 3)
      // The camera bank stores the sand, silt and root variation in COLOR_0.
      vertices[v + 6] = coast ? uv.getX(j) : r * (color?.getX(j) ?? 1)
      vertices[v + 7] = coast ? uv.getY(j) : g * (color?.getY(j) ?? 1)
      vertices[v + 8] = coast ? -1 : b * (color?.getZ(j) ?? 1)
      vertices[v + 9] = coast ? 0 : mat.metalness
      vertices[v + 10] = mat.roughness
      v += 11
    }
    // The S43 thermal blanket is built from isolated six-vertex faces.
    // Carry the corner and a stable per-face finish in one byte, so the
    // material bevel follows the existing contour, including the curved nose.
    if (families && families[start] === 4) {
      if (p.count % 6) throw Error('Non-hexagonal tile in ' + label)
      for (let j = 0; j < p.count; j += 6) {
        const base = start + j
        const seed = Math.imul(base ^ (base >>> 8), 0x9e3779b1) >>> 27
        for (let k = 0; k < 6; k++) families[base + k] = 10 + 6 * seed + k
      }
    }
    // Reflected GLB instances (in particular the port boom) need reversed winding.
    const mirror = m.determinant() < 0
    for (let i = 0; i < index.count; i += 3) {
      indices[t++] = index.getX(i) + start
      indices[t++] = index.getX(i + (mirror ? 2 : 1)) + start
      indices[t++] = index.getX(i + (mirror ? 1 : 2)) + start
    }
  }
  if (!nv || v !== nv * 11 || t !== ni) throw Error('Incomplete mesh ' + label)
  if(['stack','ship','booster'].includes(label)){
    const detail=addRelief(label,vertices,families)
    const header=new Uint32Array([nv+detail.families.length,ni+detail.indices.length])
    const raw=array=>Buffer.from(array.buffer,array.byteOffset,array.byteLength)
    const body=Buffer.concat([header,vertices,detail.vertices,indices,detail.indices].map(raw))
    if(!detail.indices.every(i=>i>=nv&&i<header[0]))throw Error('Detail index out of range')
    if(body.length!==8+44*header[0]+4*header[1])throw Error('Invalid combined mesh')
    writeFileSync(resolve(out,label+'.mesh'),body)
    writeFileSync(resolve(out,label+'.surface'),Buffer.concat([families,detail.families]))
    const report={original_vertices:nv,original_triangles:ni/3,...detail.report}
    writeFileSync(resolve(out,label+'.details.json'),JSON.stringify(report,null,2)+'\n')
    console.log(label,JSON.stringify(report))
  }else{
    if (families) writeFileSync(resolve(out, label + '.surface'), families)
    writeFileSync(resolve(out, label + '.mesh'), Buffer.from(buffer))
  }
}

// This small bank is in the original camera's local frame, separate from the
// launch site. Origin and scale stay unchanged for the animated handoff.
await writeModel('bank', [model('starbase-viewpoint', false, [0, 0, 0])])
unpackDistanceMesh('stack', 'farStack')
unpackDistanceMesh('ship', 'farShip')
unpackDistanceMesh('booster', 'farB23')

const lift = railHeight.booster - railHeight.stack
const tower = await model('starbase-tower-2')
const fall = tower.scene.getObjectByName('t2-hoist-fall')
fall.scale.y *= 1 - lift / fall.userData.freeLength
tower.scene.getObjectByName('t2-hoist-end').position.y += lift
tower.scene.updateMatrixWorld(true)
const carriage = await model('starbase-chopsticks')
carriage.scene.position.y += lift
carriage.scene.updateMatrixWorld(true)
// Export each arm closed, with the world transform baked in. Each swings about
// (side * 7.94, 23.45) by side * 0.561 radians, around the Blender +Z axis.
for (const [label, name] of [['left', 'cs-port'], ['right', 'cs-starboard']]) {
  const arm = carriage.scene.getObjectByName(name)
  const hinge = arm.getWorldPosition(new Vector3())
  console.log(label, 'pivot', hinge.x, -hinge.z, hinge.y, 'open', arm.userData.inspectionTurn[1])
  await writeModel(label, [{ scene: arm }])
  arm.visible = false
}
// Pad 1 in the source is under refurbishment. Keep the octagonal tower,
// galleries and footing, remove the cut-off arm stubs and work platforms.
// Fit the working hoist as a rigid assembly, including its sheaves, falls
// and pickups. Only the fixed carriage is baked here. Both sets of moving
// arms share the exact same local geometry through separate TLAS instances.
const pad = await model('starbase-pad-1')
for (const name of ['t1-low-carriage', 't1-cut-arms', 't1-scaffolding'])
  pad.scene.getObjectByName(name).visible = false
const secondCarriage = carriage.scene.clone(true)
secondCarriage.position.add(sceneOffset)
secondCarriage.updateMatrixWorld(true)
const hoist = tower.scene.getObjectByName('t2-hoist-house')
const secondHoist = hoist.clone(true)
hoist.matrixWorld.decompose(secondHoist.position,secondHoist.quaternion,secondHoist.scale)
secondHoist.position.add(sceneOffset)
secondHoist.updateMatrixWorld(true)
await writeModel('ground', [tower, carriage, model('starbase-ship-qd', true),
  pad, {scene:secondCarriage}, {scene:secondHoist}])
// Both levels of detail use the first nozzle plane as local z=0. Keep launch
// hardware on the assembled vehicle and use the return pose on each separate stage.
const shipHeight = placements['starship-s43'][2] - placements['super-heavy-b23'][2]
await writeModel('stack', [
  model('super-heavy-b23', false, [0, 0, 0]),
  model('starship-s43', false, [0, 0, shipHeight]),
])
await writeModel('ship', [model('starship-s43', true, [0, 0, 0])])
await writeModel('booster', [model('super-heavy-b23', true, [0, 0, 0])])
await writeModel('terrain', [
  'starbase-coast', 'starbase-pad-2', 'starbase-mount-2', 'starbase-deluge-yard',
  'starbase-tank-farm', 'starbase-trench-1',
].map(id => model(id)))
