// Measure the lower envelope of the actual catch brackets against the upper
// envelope of the two landing rails. A height-field check is local to the
// pad footprints, not a general-purpose solid collision test.
import assert from 'node:assert/strict'
import {readFileSync,writeFileSync} from 'node:fs'
import {createHash} from 'node:crypto'
import {join} from 'node:path'
import {fleet,frames,fps,armOpen,shipArmOpen} from './camera.mjs'
import {shipSite} from './site.mjs'

const at=(frames-1)/fps, source=process.argv[2]
const stage=id=>fleet(at).find(s=>s.id===id)
const step=.004,x0=4.6,y0=-.72,nx=380,ny=360
const limX=x0+nx*step,limY=y0+ny*step
const report={spacing_m:step,grid_xy:[nx,ny],abs_x_m:[x0,limX],y_m:[y0,limY],
  z_limits_m:[125,128],mesh_sha256:{},contacts:[]}
assert.equal(armOpen(at),0)
assert.equal(shipArmOpen(at),0)
function envelope(name,body){
  const data=readFileSync(join(source,name+'.mesh')),n=data.readUInt32LE(0)
  const pts=new Float32Array(data.buffer,data.byteOffset+8,n*11)
  const indices=new Uint32Array(data.buffer,data.byteOffset+8+n*44)
  assert.equal(indices.length,data.readUInt32LE(4))
  report.mesh_sha256[name]=createHash('sha256').update(data).digest('hex')
  const grids=[new Float32Array(nx*ny),new Float32Array(nx*ny)]
  // Work in the common closed-arm frame. The parked ship differs by
  // a half-turn about its longitudinal axis and a horizontal translation.
  const sign=name==='ship'?-1:1,base=body?.base.z??0
  if(body){
    const origin=name==='ship'?shipSite:{x:0,y:0}
    assert(Math.hypot(body.base.x-origin.x,body.base.y-origin.y)<1e-8)
    assert(Math.abs((sign>0?body.rot.w:body.rot.z)-1)<1e-8)
    assert.equal(body.size,1)
  }
  for(let i=0;i<indices.length;i+=3){
    const a=indices[i]*11,b=indices[i+1]*11,c=indices[i+2]*11
    const az=pts[a+2]+base,bz=pts[b+2]+base,cz=pts[c+2]+base
    if(Math.min(az,bz,cz)>128||Math.max(az,bz,cz)<125)continue
    const side=pts[a]*sign>0?1:-1
    const ax=pts[a]*sign*side,bx=pts[b]*sign*side,cx=pts[c]*sign*side
    const ay=pts[a+1]*sign,by=pts[b+1]*sign,cy=pts[c+1]*sign
    if(Math.min(ax,bx,cx)>limX||Math.max(ax,bx,cx)<x0||Math.min(ay,by,cy)>limY||Math.max(ay,by,cy)<y0)continue
    const x1=Math.max(0,Math.ceil((Math.min(ax,bx,cx)-x0)/step)),x2=Math.min(nx-1,Math.floor((Math.max(ax,bx,cx)-x0)/step))
    const y1=Math.max(0,Math.ceil((Math.min(ay,by,cy)-y0)/step)),y2=Math.min(ny-1,Math.floor((Math.max(ay,by,cy)-y0)/step))
    const det=(by-cy)*(ax-cx)+(cx-bx)*(ay-cy)
    if(Math.abs(det)<1e-16)continue
    const grid=grids[side>0?1:0]
    for(let x=x1;x<=x2;x++)for(let y=y1;y<=y2;y++){
      const X=x0+x*step,Y=y0+y*step
      const u=((by-cy)*(X-cx)+(cx-bx)*(Y-cy))/det,v=((cy-ay)*(X-cx)+(ax-cx)*(Y-cy))/det
      if(u<0||v<0||u+v>1)continue
      const z=u*az+v*bz+(1-u-v)*cz
      if(z<125||z>128)continue
      const j=y*nx+x
      if(!grid[j]||(body?grid[j]>z:grid[j]<z))grid[j]=z
    }
  }
  return grids
}
const rails=[envelope('left')[0],envelope('right')[1]]
for(const [name,obj] of [['booster',stage(42)],['ship',stage(44)]]){
  const grids=envelope(name,obj)
  for(let i=0;i<2;i++){
    let minimum=Infinity,overlap=0,touch=0,embedded=0
    const rail=rails[i],pin=grids[i]
    for(let j=0;j<rail.length;j++)if(pin[j]&&rail[j]){
      const d=pin[j]-rail[j]
      overlap++
      minimum=Math.min(minimum,d)
      if(Math.abs(d)<.001)touch++
      if(d<-.001)embedded++
    }
    assert(Math.abs(minimum)<.001&&embedded===0&&touch>1000,'Check pin seating '+name+' side '+i)
    report.contacts.push({stage:name,side:['left','right'][i],minimum_gap_m:minimum,
      overlap_samples:overlap,within_1mm:touch,penetration_over_1mm:embedded})
  }
}
writeFileSync(join(source,'contact-check.json'),JSON.stringify(report,null,2)+'\n')
console.log('All four rail contacts checked at 4 mm grid spacing')
