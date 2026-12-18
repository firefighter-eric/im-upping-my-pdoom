# Astra 是怎么在自动售货机测评里赚到 10⁴⁸ 美元的？

本版是 43 秒的中文配音开场，承接 v001.1 的票据、黑白红版式、三维钻石和逐拍出现的货架。开头滚出 48 个零，先给没听过 Vending-Bench 2 的观众交代测试规则，再用正常模型的平均成绩对比一笔异常的钻石交易。标题说的「赚到」指模拟世界的年末银行余额。GPT-6.3 Astra 最佳单局超过 10⁴⁸ 美元，逐日画面回到较早的 GPT-6.2 Astra。末句悬念与问题贴纸同场出现。

## 旁白

用户听过四个女声之后选择 ② Serena，要求旁白加速至 1.2 倍。该选择仅涉及本次试配。参考[橘鸦 Juya 的 12 月 18 日《AI 早报》](https://www.bilibili.com/video/BV1nvUhz8E7j/)开头的轻快节奏与停顿。参考节目仅作听感比较。作者的[历史介绍](https://zhuanlan.zhihu.com/p/1981801799909406717)提到过 Podcast_girl，最新一期的模型未知。本版使用本地 Qwen3-TTS 1.7B CustomVoice 8bit 的预设，未把节目音频送入 TTS 或混音。

每句使用与试听相同的中文指令、音色和采样设置。逐句单独合成并保存 24 kHz 的原始录音。FFmpeg atempo 1.20 保持音高，原始停顿保留，每句话定位到 8 拍段落里。混音另存 48 kHz 单声道人声与立体声 AAC。对齐字幕见 data/zh-CN.srt，供剪辑和复核，画面保留原有动态中文排版。完整输入、台词、随机种子与参数见 data/voice.json、provenance/takes.json 和 provenance/music.json。四声试听单独记录于 provenance/cast.json。

## 配乐和画面

临时使用 [Voxel Revolution](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN2000025&Search=Search)，Kevin MacLeod（incompetech.com），[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)。节选开头 43.28 秒，原速 122 BPM。底乐降低 14 dB，旁白期间再降低至多 5.6 dB，结尾淡出。源曲和以前的交付均保留。全片曲目、时长、人工批准和其他权利待确认。

C++、CoreGraphics、CoreText，1920 × 1080，30 fps，每帧四次固定时间采样，快门 0.2 帧。标题下方扩大单局纪录说明，末镜按语音落点亮出问题。完整叙事建议见 DISCUSSION.md。
