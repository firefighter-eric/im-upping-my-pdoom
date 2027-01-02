import {build} from './lens.mjs'
// Same airframe and heading on two sets. Allow room for the landing gear.
const shots=['air','ground'].map((mode,i)=>({
 id:16,title:'J-20',desc:'歼-20   /   鸭翼布局',chapter:4,mode,
 from:2190,to:2196,light:1.3,
 cam:i?[49,4.5,25.6,0,2.2,.35,.035,-.02]:[49,14,25.6,0,2.4,.35,.035,-.02,-9,2]
}))
build(shots,'study')
