from pathlib import Path
import json
v=Path(__file__).resolve().parents[1]
table="""0.09|0.87|Anthropic 开源了一门新的编程语言|电路抬起，芯片展开
2.58|2.96|叫 Rattle|名称接通信号
3.46|4.48|它想让 AI 写完代码|代码纸带成形
4.76|5.56|再交一份数学证明|证明纸从代码纸后展开
5.97|6.31|证明什么？|双页锁合
7|8.04|程序真的按要求做了|检查要求的印记
8.46|10.23|平时，我们怎么知道代码写对了？|测试仪开始接收样本
11.02|11.41|跑测试|机械计数器启动
11.71|12.84|可就算测了一亿次|计数器滚至一亿
13.35|13.65|全对|检验通过
13.96|14.82|那第一亿零一次，能保证吗？|第九位变一，待测问号
16.2|16.95|来看这条弹幕|镜头钻进解压流
17.35|18.04|里面全是「加油」|词条连续飞过
18.46|19.74|假设 AI 写了个解压程序|程序旋转接管
20.21|20.79|先写一个「加油」|单张弹幕票
21.21|21.89|然后整段复制|两页互印
22.48|23.35|数量够了就停|检测数量
23.71|24.72|测两个，正确|两张票通过
25.28|26.17|再测四个和八个，全都正确|两次打勾
27.21|29.02|1,024 个？也对|阵列铺满
29.45|31.64|就连 1,048,576 个|百万计数大字压印
31.93|32.37|都一个不差|五项通过
32.72|33.90|现在，只要七个|收拢为巨大的 7
34.47|35.16|一个变两个|一张分裂
35.91|36.54|两个变四个|两路复制
37.5|38.16|四个变……|悬停，停乐
38.98|39.1|八个！|第八张冲破终点
39.97|41.15|一百多万个都能做对|对准越界位置
41.8|42.77|怎么偏偏栽在七个上？|放大第八张
43.22|43.76|刚才那些数|测试点回放
44.02|45.15|从一开始反复翻倍|翻倍链展开
45.56|46.12|每个都能碰到|已测点高亮
46.47|47.55|可从四直接翻到八|缩入局部等距数轴
47.93|48.69|刚好跳过了七|七号空位显现
48.96|49.34|怎么改？|轨道倒放
49.87|50.9|每次翻倍，最多补到目标|缺口标注
51.45|52.59|已经有四个，还差三个|突出空位
53.02|53.71|就只复制三个|落地恰好七张
53.97|55.37|接下来这一步，才是关键|从测试转向证明
55.71|56.36|只要没到目标|阶梯起点
56.68|57.6|每轮就至少多一个|上升箭头
57.96|58.66|又绝不会超过目标|封顶标尺
59.22|60.14|所以无论你要多少个|同时展示多组不同目标
60.51|61.36|最后都只能停在那个数上|同一边界
62.21|63.69|这一段推理，就覆盖了所有正整数|单个样本变为任意正整数
64.46|65.4|这就是形式化验证的思路|形式化验证大字
66.21|67.26|可数学证明早就有了|纸张与公式进入画面
68.12|68.62|为什么是现在？|压低镜头，问句
69.2|70.28|因为写证明太费工夫了|证明页积叠
70.99|71.86|现在，AI 能帮忙写了|AI 自动排版
72.71|74.29|用 Rattle，你可以把要求写进程序|参考版与优化版入场
75.14|75.98|让 AI 补上证明|对齐输出
76.38|77.43|再由机器逐步检查|机器逐步核查
77.96|78.47|速度呢？|仪表翻转
78.95|79.75|官方一组解压测试里|测试条件
80.33|81.05|验证过的程序|光标沿数值轴前进
81.51|82.52|每秒还多处理了五成数据|1.51 倍
83.21|84.05|未来，AI 写代码|代码页
84.41|84.99|AI 写证明|证明页
85.29|86.09|机器检查证明|压印
86.46|86.91|那人呢？|只留问号
87.45|88.23|我们得想清楚|拉远思考
88.91|89.79|到底要它证明什么？|设定要求，最后留白"""
cues=[]
for row in table.splitlines():
    a,t,txt,action=row.split('|')
    a=float(a);t=float(t)
    cues.append(dict(caption=txt,show=a,target=t,frame=round(t*30),hit=action,nearestBeat=round(2*t)/2,beatOffset=round(t-round(2*t)/2,3)))
def stamp(a):
    m=round(a*1000)
    return f"00:{m//60000:02}:{m//1000%60:02},{m%1000:03}"
srt=[];h=['struct Caption{double a,b;const char *txt;};','const Caption captions[]={']
for item,nextcue in zip(cues,cues[1:]+[dict(show=90.68)]):
 a,b,txt=item['show'],nextcue['show'],item['caption']
 assert a<=item['target']<b
 item['end']=b
 srt.append(f'{len(srt)+1}\n{stamp(a)} --> {stamp(b)}\n{txt}\n')
 h.append('{%.3f,%.3f,"%s"},'%(a,b,txt))
(v/'data/zh-CN.srt').write_text('\n'.join(srt))
(v/'production/timeline.hpp').write_text('\n'.join(h+['};'])+'\n')
(v/'data/storyboard.json').write_text(json.dumps(dict(cues=cues,tempo=120,clock="Mix 0 s, no shift. Speech and effects drive primary hits. Beat animates the outer scales. Music rests after the hundred millionth test, at the eighth cheer and at the final questions.",words="provenance/asr.json",review="Automatic timing estimates plus phrase edits. ASR spellings for Anthropic and Rattle replaced with official ones in subtitles."),ensure_ascii=False,indent=2)+'\n')
