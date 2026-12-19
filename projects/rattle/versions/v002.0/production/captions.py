from pathlib import Path
import json
v=Path(__file__).resolve().parents[1]
rows=[
(.12,'开发 Claude 的 Anthropic'),(1.76,'刚开源了一门新编程语言，叫 Rattle'),(4.46,'它支持形式化验证'),(6.19,'也就是说，你可以用数学证明'),(8.42,'检查程序有没有按要求做事'),(10.46,'那，跑起来有多快？'),(13.2,'在官方一组整文件解压测试里'),(15.54,'验证过的程序比对照组快了大约五成'),(18.19,'不过，假如 AI 把你的程序改快了'),(20.69,'它是想到了更好的办法'),(22.78,'还是偷偷少干了点活儿？'),(25.18,'比如，把 3、1、3、2 从小到大排好'),(28.44,'现在你当检查员'),(30.02,'只看一条，从左往右，数字不能变小'),(32.94,'1、2、3、3'),(36.01,'通过'),(36.7,'擦掉一个 3 呢？'),(38.22,'1、2、3'),(40.57,'也通过'),(41.43,'那我把它们全擦了呢？'),(43.32,''),(43.93,'你还真找不到两个排反的数'),(46.15,'所以，排序还有第二条要求'),(48.69,'每个数原来有几个，排完还得有几个'),(51.69,'现在，交白卷就过不了关了'),(54.4,'')]
def stamp(a):return '00:00:%02d,%03d'%(int(a),round(a*1000)%1000)
srt=[];h=['struct Caption{double a,b;const char *txt;};','const Caption captions[]={']
for (a,text),(b,_) in zip(rows,rows[1:]):
 if not text:continue
 srt.append(f'{len(srt)+1}\n{stamp(a)} --> {stamp(b)}\n{text}\n')
 h.append('{%.3f,%.3f,"%s"},'%(a,b,text))
(v/'data/zh-CN.srt').write_text('\n'.join(srt))
(v/'production/timeline.hpp').write_text('\n'.join(h+['};'])+'\n')
