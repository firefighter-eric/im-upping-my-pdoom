from pathlib import Path
import json
v=Path(__file__).resolve().parents[1]
table="""0.09|0.88|Anthropic 开源了一门新的编程语言|芯片旋转，四层电路抬升
2.63|2.99|叫 Rattle|星芒在芯片引脚接通
3.46|4.03|它有两个特别有意思的地方|白橙对开，证明和测速同场
5.21|6.59|第一，它支持形式化验证|把证明字样放大，验证染橙
7.40|8.90|可以用数学证明程序符合要求|检查镜穿过推理网络
9.47|10.45|第二，在官方的一组解压测试中|镜片转化为测速表
11.85|12.62|用它写的程序|对齐基准原点
13.34|14.36|每秒能多处理约 50% 的数据|橙柱到达 1.51 倍
15.70|16.61|但问题来了|路径折入山脊
17.42|18.96|如果 AI 把你的程序改快了|火花沿曲线追镜
19.45|20.23|你怎么知道|问号从线框浮出
20.61|21.57|它没有顺手把结果也改了？|结果字样旋转靠近
22.19|23.41|假设你正在解压一条弹幕|穿入字节隧道
23.96|25.09|里面一共写了七个「加油」|七张票按序飞出
25.71|26.43|一般的办法|运动场展开轨道
26.79|27.60|是先写一个|起始票落地
27.96|29.02|再重复复制六次|依次复制六张
29.22|30.52|但 AI 想到了一个更省事的办法|环形文字聚焦复制轴
31.46|33.40|每次直接复制已经写好的全部内容|两张原稿与两张副本
33.97|34.66|一个变两个|一张分裂成两张
35.41|36.04|两个变四个|两张并行复制成四张
37.00|37.65|四个变……|四张停留，预备起跳
38.48|38.60|八个！|第八张撞碎终点，音乐断开
39.47|40.75|等等，是不是多了一个？|镜头压向越线的第八张
41.46|42.45|那我们加一条规则|反转退回四张
43.02|44.36|每次复制，都不能超过还缺的数量|余量标尺合拢
45.22|45.82|现在有四个|标出已有四个
46.30|46.65|还差三个|三个空位橙色描边
47.41|48.21|那就只复制三个|三张跨过，七张刚好
48.71|49.97|这样，每次数量都会增加|阶梯上升
50.47|51.59|又永远不会超过目标|碰到上限
51.97|52.56|无论你要七个|镜头悬在七个词之上
52.91|53.41|还是七百零一个|拉远至 701 个单元
54.05|54.63|这套逻辑都成立|汇聚为等号
55.21|56.23|这就是形式化验证的思路|回到验证主题
56.97|59.14|AI 可以把这样的数学推理写成证明|两条计算路径迭合
59.47|60.49|再由机器逐步检查|检查门亮起
60.97|62.12|未来，当 AI 告诉你|折回起始芯片
62.59|63.58|它把程序优化好了|双轨脉冲同时到达
63.97|65.33|你或许可以直接问它一句|旋转聚焦文字
65.96|66.35|快了多少？|测速表进入全幅
66.97|67.22|证明呢？|第二问压印，星芒收束"""
cues=[]
for row in table.splitlines():
    a,t,txt,action=row.split('|')
    a=float(a);t=float(t)
    cues.append(dict(caption=txt,show=a,target=t,frame=round(t*30),hit=action,nearestBeat=round(2*t)/2,beatOffset=round(t-round(2*t)/2,3)))
def stamp(a):
    m=round(a*1000)
    return f"00:{m//60000:02}:{m//1000%60:02},{m%1000:03}"
srt=[];h=['struct Caption{double a,b;const char *txt;};','const Caption captions[]={']
for item,nextcue in zip(cues,cues[1:]+[dict(show=68.65)]):
 a,b,txt=item['show'],nextcue['show'],item['caption']
 assert a<=item['target']<b
 item['end']=b
 srt.append(f'{len(srt)+1}\n{stamp(a)} --> {stamp(b)}\n{txt}\n')
 h.append('{%.3f,%.3f,"%s"},'%(a,b,txt))
(v/'data/zh-CN.srt').write_text('\n'.join(srt))
(v/'production/timeline.hpp').write_text('\n'.join(h+['};'])+'\n')
(v/'data/storyboard.json').write_text(json.dumps(dict(cues=cues,tempo=120,clock="Mix 0 s, no shift. Speech and effects drive primary hits. Beat animates the outer scales. Music rests for the eighth cheer and final questions.",words="provenance/asr.json",review="Automatic timing estimates plus phrase edits. ASR spellings for Anthropic and Rattle replaced with official ones in subtitles."),ensure_ascii=False,indent=2)+'\n')
