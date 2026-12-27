import {Vector3} from 'three'
import layout from './flight16/flight16-layout.json' with {type:'json'}

// The GLBs are placed in Blender metres. The original vehicle axis is (0,0).
// Keep the two foundations at their surveyed coordinates and use the same
// tower-to-vehicle offset and carriage height on the second installation.
const placement=id=>new Vector3(...layout.placements[id])
export const boosterTower=placement('starbase-tower-2')
export const shipTower=placement('starbase-pad-1')
export const shipSite=shipTower.clone().sub(boosterTower)
export const sceneOffset=new Vector3(shipSite.x,shipSite.z,-shipSite.y)
