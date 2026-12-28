// Cinematic surface additions in the vehicle's original Z-up coordinates.
// Flatten once into the same triangle buffers used by every ray. The GLBs
// remain the source of all profiles, flight hardware, flaps and tile faces.
import assert from 'node:assert/strict'

const tau=2*Math.PI, deg=tau/360
const brushed=[.44,.467,.50,.88,.30,204]
const edge=[.63,.661,.684,.87,.25,204]
const titanium=[.185,.205,.227,.76,.41,205]
const dark=[.046,.052,.058,.52,.52,205]
const gasket=[.018,.021,.026,.09,.76,206]
const ceramic=[.015,.018,.023,.02,.78,202]
const rivulet=[.346,.328,.305,.86,.34,203]
const rnd=i=>((Math.imul(i^0x18398c,0x7937a37d)>>>0)/4294967296)
const unit=([x,y,z])=>{const s=1/Math.max(1e-10,Math.hypot(x,y,z));return [x*s,y*s,z*s]}
const plus=(a,b,k=1)=>[a[0]+k*b[0],a[1]+k*b[1],a[2]+k*b[2]]
const radial=a=>[Math.cos(a),Math.sin(a),0]
const along=a=>[-Math.sin(a),Math.cos(a),0]
const up=[0,0,1]
function cross(a,b){
  return [a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]]
}
function grow(array,len) {
  if(array.length>=len)return array
  const dst=new array.constructor(Math.max(len,array.length*2))
  dst.set(array)
  return dst
}
class Relief {
  constructor(original) {
    this.original=original
    this.attributes=new Float32Array(11*65536)
    this.finish=new Uint8Array(65536)
    this.indices=new Uint32Array(196608)
    this.count=0
    this.used=0
    this.report={bevelled_tiles:0,shell_rings:0,service_panels:0,raceway_clamps:0}
    this.z=0
  }
  vertex(p,n,mat) {
    const i=this.count++
    this.attributes=grow(this.attributes,this.count*11)
    this.finish=grow(this.finish,this.count)
    this.attributes.set([p[0],p[1],p[2]+this.z,...n,mat[0],mat[1],mat[2],mat[3],mat[4]],i*11)
    this.finish[i]=mat[5]
    return this.original+i
  }
  quad(a,b,c,d) {
    this.indices=grow(this.indices,this.used+6)
    this.indices.set([a,b,c,c,d,a],this.used)
    this.used+=6
  }
  flat(points,mat) {
    const n=unit(cross(plus(points[1],points[0],-1),plus(points[3],points[0],-1)))
    const ids=points.map(p=>this.vertex(p,n,mat))
    this.quad(...ids)
  }
  // Displace and inset the authored six corners. New shoulder quads run down
  // to the existing seal walls. A tiny change in tile seating breaks up a
  // perfectly uniform specular response without replacing the tile layout.
  tiles(v,family){
    for(let i=0;i<this.original;i++) {
      if(family[i]<10)continue
      const p=[]
      let center=[0,0,0],normal=[0,0,0]
      for(let j=0;j<6;j++){
        assert.equal((family[i+j]-10)%6,j)
        const k=(i+j)*11
        p.push([v[k],v[k+1],v[k+2]])
        center=plus(center,p[j],1/6)
        normal=plus(normal,[v[k+3],v[k+4],v[k+5]])
      }
      normal=unit(normal)
      const face=[]
      const id=this.report.bevelled_tiles++
      const height=.0045+.0055*rnd(id*7)
      const tilt=plus(plus([0,0,0],unit(plus(p[1],center,-1)),.04*(rnd(id*31)-.5)),unit(plus(p[3],center,-1)),.044*(rnd(id*23)-.5))
      const normalTop=unit(plus(normal,tilt))
      for(let j=0;j<6;j++) {
        const d=plus(p[j],center,-1)
        const top=plus(plus(center,d,.889),normal,height-.89*(d[0]*tilt[0]+d[1]*tilt[1]+d[2]*tilt[2]))
        face.push(top)
        const k=(i+j)*11
        v.set(top,k)
        v.set(unit(plus(normalTop,unit(d),.028)),k+3)
      }
      for(let j=0;j<6;j++) {
        const k=(j+1)%6
        this.flat([p[j],p[k],face[k],face[j]],ceramic)
      }
      i+=5
    }
  }
  // Crown and shoulders aligned to each welded cylinder course. The inner
  // lip lies under the vessel skin, including where the frost cover overlaps.
  seam(z,row,upper) {
    const count=upper?180:352
    const start=upper?deg*8:0,span=upper?deg*164:tau
    let prev
    for(let i=0;i<=count;i++){
      const a=start+span*i/count
      const r=radial(a)
      const h=z+.004*Math.sin(14*a+row)+.0022*Math.cos(51*a-row)
      const bead=.002*Math.sin(99*a+row*3)+.0024*Math.sin(45*a)
      const profile=[[-.037,4.492,-.63],[-.024,4.509,-.44],[-.006,4.517+bead,-.092],[.009,4.517+bead,.116],[.024,4.507,.57],[.035,4.492,.73]]
      const line=profile.map(([dz,radius,slope])=>this.vertex([radius*r[0],radius*r[1],h+dz],unit(plus(r,up,slope)),rivulet))
      if(prev)for(let j=0;j<line.length-1;j++)this.quad(prev[j],line[j],line[j+1],prev[j+1])
      prev=line
    }
    this.report.shell_rings++
  }
  // A cylindrical patch of a rounded rectangle with a profiled edge.
  // Tangential coordinates are measured along the hull, not in screen space.
  plate(angle,z,radius,width,height,bevel,depth,mat,side=mat) {
    const outline=[]
    const cut=Math.min(width*.47,height*.47,bevel)
    for(let j=0;j<4;j++) {
      const x=(j===0||j===3?1:-1)*(width/2-cut)
      const y=(j<2?1:-1)*(height/2-cut)
      for(let k=0;k<=4;k++){
        const a=tau*(4*j+k)/16
        outline.push([x+cut*Math.cos(a),y+cut*Math.sin(a)])
      }
    }
    const point=([x,y],dr,f)=>{const a=angle+x*f/radius;return [(radius+dr)*Math.cos(a),(radius+dr)*Math.sin(a),z+y*f]}
    const bevelWidth=Math.min(.018,depth*.48,.2*Math.min(width,height))
    const ratio=1-2*bevelWidth/Math.min(width,height)
    const core=this.vertex(point([0,0],depth,1),radial(angle),mat)
    for(let j=0;j<outline.length;j++){
      const p=outline[j],q=outline[(j+1)%outline.length]
      const top=point(p,depth,ratio),next=point(q,depth,ratio)
      const a=this.vertex(top,radial(angle+p[0]*ratio/radius),mat)
      const b=this.vertex(next,radial(angle+q[0]*ratio/radius),mat)
      this.indices=grow(this.indices,this.used+3)
      this.indices.set([core,a,b],this.used);this.used+=3
      this.flat([point(p,0,1),point(q,0,1),point(q,depth-bevelWidth,1),point(p,depth-bevelWidth,1)],side)
      this.flat([point(p,depth-bevelWidth,1),point(q,depth-bevelWidth,1),next,top],mat)
    }
  }
  stud(angle,z,radius,size,mat){
    const r=radial(angle),t=along(angle),p=[radius*r[0],radius*r[1],z]
    const loop=(a,k)=>plus(plus(p,t,size*Math.cos(a)*k),up,size*Math.sin(a)*k)
    for(let j=0;j<6;j++){
      const a=loop(tau*j/6,1),b=loop(tau*(j+1)/6,1)
      const c=plus(loop(tau*(j+1)/6,.81),r,.56*size),d=plus(loop(tau*j/6,.81),r,.56*size)
      this.flat([a,b,c,d],mat)
    }
    const top=a=>plus(loop(a*tau/6,.81),r,.56*size)
    this.flat([top(0),top(1),top(2),top(3)],mat)
    this.flat([top(3),top(4),top(5),top(0)],mat)
  }
  panel(az,z,w,h,vent=false) {
    const a=az*deg
    this.plate(a,z,4.485,w+.115,h+.115,.13,.060,titanium,dark)
    this.plate(a,z,4.543,w+.039,h+.039,.111,.017,gasket)
    this.plate(a,z,4.559,w,h,.097,.025,vent?titanium:brushed,titanium)
    for(const i of [-1,1])for(const j of [-1,1]){
      this.stud(a+i*(w*.50-.068)/4.58,z+j*(h*.5-.064),4.582,.031,edge)
    }
    if(vent){
      for(let k=-1;k<=1;k++){
        this.plate(a,z+k*.095,4.583,w*.55,.064,.022,.009,gasket)
        this.plate(a,z+k*.095+.023,4.591,w*.55,.019,.008,.014,edge)
      }
    } else {
      this.plate(a,z-h*.17,4.583,.155,.077,.02,.012,dark)
      this.plate(a,z-h*.17+.009,4.594,.105,.03,.01,.012,edge)
    }
    this.report.service_panels++
  }
  // Brackets on the existing long pipe fairings. Folded flanges and a
  // recessed joint keep a sense of depth on the unlit side of the vehicle.
  straps(degrees,first,last,step,r,width) {
    const a=degrees*deg
    for(let z=first;z<last;z+=step) {
      this.plate(a,z,r-.029,width,.135,.036,.053,titanium,dark)
      this.plate(a,z,r+.022,width-.024,.071,.023,.024,edge,brushed)
      for(const s of [-1,1]){
        const side=a+s*(width-.09)*.5/r
        this.stud(side,z,r+.041,.033,dark)
        this.plate(a+s*(width-.021)*.5/r,z,(4.491+r)*.5,.036,.121,.014,(r-4.49)*.5+.025,brushed,titanium)
      }
      this.report.raceway_clamps++
    }
  }
  build(name,v,family){
    this.tiles(v,family)
    if(name!=='ship'){
      for(let j=1;j<35;j++)this.seam(4.315+1.855657*j+.009,j,false)
      this.straps(90,34.46,62,1.855657,4.724,.653)
      // Small inspection panels on the free arcs between the chines, tank
      // breaks, existing boxes and fin roots. Sizes are artistic choices.
      for(const panel of [[128,60.97,.61,.54,1],[128,59.82,.38,.38],[-131,59.18,.53,.53,1],
        [-158,47.85,.73,.60],[175,45.88,.4,.39],[153,36.73,.54,.68,1],[-124,32.97,.69,.59,1],
        [-126,31.97,.38,.38],[-60,44.13,.56,.56],[13,57.99,.49,.49,1],[36,36.64,.61,.6],
        [55,26.01,.45,.46],[-177,23.85,.63,.59,1],[-97,17.89,.48,.49],[25,9.03,.72,.68,1]])this.panel(...panel)
      for(const a of [0,180,-90]){
        // Service plates follow the existing bearing at the grid-fin root.
        for(const side of [-1,1]){
          const az=(a+side*12.6)*deg
          this.plate(az,65.25,4.491,.32,1.21,.088,.092,titanium,dark)
          for(const dz of [-.48,-.25,.25,.48])this.stud(az,65.25+dz,4.579,.05,edge)
          this.plate(az,65.25,4.582,.194,.29,.06,.023,dark)
        }
      }
    }
    if(name!=='booster'){
      this.z=name==='stack'?72.30:0
      for(let j=1;j<21;j++)if(j!==18)this.seam(.232+1.84194*j+.009,j,true)
      for(const a of [74,106])this.straps(a,4.83,31.34,1.84194,4.839,.48)
      for(const panel of [[48,30.57,.62,.46,1],[53,29.26,.38,.38],[62,21.47,.65,.53],
        [126,25.18,.47,.43,1],[37,16.02,.47,.59,1],[140,12.18,.49,.61],[92,6.72,.78,.69,1]])this.panel(...panel)
    }
    this.z=0
    const ext=this.attributes.subarray(0,this.count*11)
    assert(ext.every(Number.isFinite)&&this.used%3===0)
    return {vertices:ext,indices:this.indices.subarray(0,this.used),families:this.finish.subarray(0,this.count),
      report:{...this.report,added_vertices:this.count,added_triangles:this.used/3}}
  }
}
export const addRelief=(label,vertices,families)=>new Relief(families.length).build(label,vertices,families)
