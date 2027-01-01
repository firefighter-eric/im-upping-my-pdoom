// A stylised mechanical insert, drawn in metres at unit radius. Independent
// retainers, socket heads and washers catch grazing light in the macro shots.
// This is set dressing for the cutaway, not a measured flight part.
import fs from 'node:fs'
import path from 'node:path'
import {createHash} from 'node:crypto'

export function fittings(cache) {
  const verts=[], indices=[]
  const steel=[.82,.45,.51,.57,.23],brass=[.81,.56,.27,.096,.24]
  const nickel=[.91,.69,.67,.62,.157],black=[.62,.052,.058,.067,.37]
  // Revolve a clockwise radial section. Duplicate normals at turned edges.
  function turn(id,mat,profile,span=128,dx=0,dz=0,phase=0){
    for(let k=0;k<profile.length;k++){
      const [r,y]=profile[k],[u,v]=profile[(k+1)%profile.length]
      const norm=Math.hypot(u-r,v-y)
      if(!norm) continue
      for(let j=0;j<span;j++){
        const first=verts.length/12
        for(let q=0;q<2;q++){
          const a=phase+(j+q)*Math.PI*2/span
          const theta=span===6?phase+(j+.5)*Math.PI/3:a
          for(const [rad,h] of [[r,y],[u,v]]){
            verts.push(dx+rad*Math.sin(a),h,dz+rad*Math.cos(a),id,
              (v-y)*Math.sin(theta)/norm,(r-u)/norm,(v-y)*Math.cos(theta)/norm,
              mat[0],mat[1],mat[2],mat[3],4+mat[4])
          }
        }
        indices.push(first,first+2,first+1,first+1,first+2,first+3)
      }
    }
  }
  function ring(id,mat,inner,outer,y,h,n=128,x=0,z=0,a=0){
    const b=Math.min((outer-inner)*.16,h*.26)
    turn(id,mat,[[inner+b,y],[outer-b,y],[outer,y+b],[outer,y+h-b],[outer-b,y+h],[inner+b,y+h],[inner,y+h-b],[inner,y+b]],n,x,z,a)
  }
  ring(0,steel,.902,1.057,-.033,.067)
  ring(0,nickel,.893,.919,-.069,.116)
  ring(0,black,1.053,1.068,-.026,.021)
  ring(0,brass,1.053,1.072,.002,.014)
  ring(1,black,.902,1.029,.034,.012)
  ring(2,nickel,.913,1.02,.046,.023)
  ring(2,brass,.915,.933,.065,.013)
  for(let i=0;i<36;i++){
    const a=i*Math.PI/18,x=.978*Math.sin(a),z=.978*Math.cos(a)
    ring(3+i,black,.018,.053,.069,.009,16,x,z,a)
    ring(3+i,i%4?steel:brass,.018,.049,.078,.007,16,x,z,a)
    const bolt=39+i
    ring(bolt,steel,.004,.021,-.049,.135,12,x,z,a)
    for(let j=0;j<6;j++)ring(bolt,nickel,.02,.024,-.047+j*.012,.005,10,x,z,a)
    ring(bolt,nickel,.015,.043,.085,.033,6,x,z,a)
    ring(bolt,black,.001,.016,.095,.005,6,x,z,a)
    ring(bolt,steel,.005,.036,-.074,.032,6,x,z,a)
  }
  const data=Buffer.concat([Buffer.from(new Uint32Array([verts.length/12,indices.length]).buffer),
    Buffer.from(new Float32Array(verts).buffer),Buffer.from(new Uint32Array(indices).buffer)])
  fs.writeFileSync(path.join(cache,'collar.bin'),data)
  return {kind:'procedural set dressing for illustrative macro',poses:75,
    triangles:indices.length/3,sha256:createHash('sha256').update(data).digest('hex')}
}
