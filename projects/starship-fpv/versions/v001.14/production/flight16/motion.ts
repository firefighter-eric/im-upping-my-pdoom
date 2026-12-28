// Measurements in a 540 × 960 reference gate, left to right, top to bottom.
// One unit of time is the interval between consecutive exposures of one vehicle.
import tracks from './tracks.json' with { type: 'json' }

export const { cycle, fps, frames, origin } = tracks
export const duration = frames / fps
export const maxExposures = 40
export const stride = 12
export const groups = ['ground', 'stack', 'ship', 'booster'] as const
export type Layer = 'all' | Exclude<(typeof groups)[number], 'ground'>
const vehicles: [number, number[][], number][] = [
  [1, tracks.stack, 72.3 + 52.1], [2, tracks.ship, 52.1], [3, tracks.booster, 72.3],
]
const rad = Math.PI / 180
const clamp = (t: number) => Math.min(1, Math.max(0, t))

// Shape-preserving Hermite interpolation: keep high acceleration and avoid
// overshoot at first engine light, pitch reversal, flame-out and contact.
export function sample(track: number[][], u: number) {
  const i = track.findIndex(([t]) => t > u)
  if (i < 0) return track.at(-1)!.slice(1)
  if (i === 0) return track[0].slice(1)
  const a = track[i - 1], b = track[i]
  const span = b[0] - a[0]
  const t = (u - a[0]) / span
  return a.slice(1).map((v, k) => {
    const j = k + 1
    const slope = (x: number[], y: number[]) => (y[j] - x[j]) / (y[0] - x[0])
    const tangent = (p: number, q: number) => p * q > 0 ? 2 * p * q / (p + q) : 0
    const m = slope(a, b)
    const left = i > 1 ? tangent(slope(track[i - 2], a), m) : m
    const right = i + 1 < track.length ? tangent(m, slope(b, track[i + 1])) : m
    return v + t * t * (3 - 2 * t) * (b[j] - v) +
      span * t * (1 - t) * ((1 - t) * left - t * right)
  })
}
const scale = .801
const mountY = 924.45
const bearing = -36
// Each row is three vec4s, shared by the offline and browser renderers.
// Gate point, projected scale and roll | height, elevation, azimuth and opacity |
// path, exposure age, exhaust length and exhaust width.
export function pose(f: number, layer: Layer = 'all') {
  const phase = ((f - origin + cycle) % cycle) / cycle
  const frame = []
  // With a tilted wide-angle lens, verticals near the edge converge slightly.
  frame.push([259.5, mountY, scale, .039, 0, -.054, -41 * rad, 1, 0, 0, 0, 0])
  for (const [kind, track, h] of vehicles) {
    if (layer !== 'all' && layer !== groups[kind]) continue
    for (let i = 0; i + phase <= track.at(-1)![0]; i++) {
      const u = i + phase
      let [x, y, len, tilt, tail, diameter, alpha] = sample(track, u)
      let az = bearing, elevation = -.05
      if (kind === 1) {
        elevation -= clamp((u - 1) / 12) * .94
        az -= 4 * Math.sin(.5 * u)
        alpha *= clamp(u * 6)
      } else if (kind === 2) {
        az = -53 - 15 * clamp((u - 7) / 5) + 8 * Math.sin(.81 * u)
        elevation = -.08 - .24 * clamp((10 - u) / 4) + .09 * Math.sin(1.72 * u)
      } else {
        az = bearing + 146 * clamp((6.5 - u) / 4) + 15 * Math.sin(2.17 * u)
        elevation -= clamp((8 - u) / 6) * .54
        alpha *= clamp(u * 4) * clamp((9.29 - u) * 1.94)
      }
      frame.push([x, y, len / (h * Math.cos(elevation)), tilt * rad, h, elevation, az * rad, alpha, kind, u, tail, diameter])
    }
  }
  if (frame.length >= maxExposures) throw Error('Increase frame capacity')
  return frame
}
