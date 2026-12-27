// Derived from 3d-studio scripts/flight16/geometry.mjs, revision 1b3be9f.
// The GLBs and assembly layout live in this project. Only derived caches go to out.
import { execFileSync } from 'node:child_process'
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs'
import { resolve } from 'node:path'
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js'
import { Matrix3, Matrix4, Vector3 } from 'three'

const out = resolve(process.argv[2] ?? '.cache/starship-fpv')
mkdirSync(out, { recursive: true })
const { placements, railHeight } = JSON.parse(readFileSync(new URL('./flight16/flight16-layout.json', import.meta.url)))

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
  const b = readFileSync(new URL('../../../sources/models/' + id + '.glb', import.meta.url))
  const loader = new GLTFLoader()
  if (id === 'starbase-coast') {
    loader.register(() => ({ name: 'OfflineCoast', loadTexture: async () => null }))
  }
  const { scene, parser } = await loader.parseAsync(b.buffer.slice(b.byteOffset, b.byteOffset + b.length), '')
  if (id === 'starbase-coast') await writeCoast(parser)
  if (pose) inspectionPose(scene)
  const [x, y, z] = location
  scene.position.set(x, z, -y)
  scene.updateMatrixWorld(true)
  return { scene, pose }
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
  let v = 0, t = 0
  for (const { obj, pose } of objects) {
    m.makeRotationX(Math.PI / 2).multiply(obj.matrixWorld)
    n.getNormalMatrix(m)
    const mat = obj.material
    const [r, g, b] = (pose && mat.userData.returnTone) || mat.color.toArray()
    const { attributes: { position: p, normal: a, uv }, index } = obj.geometry
    const coast = mat.name === 'bc-flats'
    if (coast && !uv) throw Error('Missing coastline UVs')
    const start = v / 11
    for (let j = 0; j < p.count; j++) {
      pos.fromBufferAttribute(p, j).applyMatrix4(m)
      normal.fromBufferAttribute(a, j).applyNormalMatrix(n)
      pos.toArray(vertices, v)
      normal.toArray(vertices, v + 3)
      vertices[v + 6] = coast ? uv.getX(j) : r
      vertices[v + 7] = coast ? uv.getY(j) : g
      vertices[v + 8] = coast ? -1 : b
      vertices[v + 9] = coast ? 0 : mat.metalness
      vertices[v + 10] = mat.roughness
      v += 11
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
  writeFileSync(resolve(out, label + '.mesh'), Buffer.from(buffer))
}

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
await writeModel('ground', [tower, carriage, model('starbase-ship-qd', true)])
await writeModel('booster', [model('super-heavy-b23', true, [0, 0, 0])])
await writeModel('terrain', [
  'starbase-coast', 'starbase-pad-2', 'starbase-mount-2', 'starbase-deluge-yard',
  'starbase-tank-farm', 'starbase-pad-1', 'starbase-trench-1',
].map(id => model(id)))
