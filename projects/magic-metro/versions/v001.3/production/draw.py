from pathlib import Path
exec(compile((Path(__file__).with_name("summer.py")).read_text(),'summer.py','exec'))
if args.scene=='station':station()
else:exec(compile((base/'production/map.py').read_text(),'map.py','exec'))
print("OBJECTS",len(s.objects),flush=True)
frames=[int(x) for x in args.frames.split(',')] if args.frames else range(start,end+1)
for f in frames:
    out=dst/f'{f:04d}.png'
    if out.exists():raise FileExistsError(out)
    t=time.monotonic();s.frame_set(f);s.render.filepath=str(out)
    bpy.ops.render.render(write_still=True)
    print(f'EXPOSED {f} {time.monotonic()-t:.2f}s',flush=True)

