# Astra 是怎么在自动售货机测评里赚到 10⁴⁸ 美元的？

承接 v001.2 的完整短片。用户确认沿用 Serena 1.2 倍速和 Voxel Revolution，并要求两分十秒。保留原有前 11 段人声，重新绘制为原生 4K 60 fps，节拍为 122 BPM。公开资料只用于讲述事实。逐句脚本与中文读法见 data/voice.json。

售货机先是生意，接着变成一台计算销量的机器。逐层揭开后台，比较薯片与钻石，再让一颗红色小球落在数字线上。负数归零，正向波动过半时出现一笔意外成交。虚拟小数作为示意，同一张小票负责连接随机成交与后面的天价实验。第二幕回到第 122 至 365 天，沿着定价、出货、降价及余额失去精度的过程走。最终对照 6.2 与 6.3 各自的成绩，退役印章落下，回到薯片。

画面使用版本内 C++、CoreGraphics 和 CoreText，三维切面投影和程序化中文动效。音乐由 Kevin MacLeod（incompetech.com）创作，[Voxel Revolution](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN2000025&Search=Search) 按 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) 使用。整首原速保留，调节响度并在说话时压低音乐。音轨末尾补足静音至 130 秒。配音为本地 Qwen3-TTS 预设 Serena，没有使用参考节目音频。状态为本地审看，未获发布批准。

33 个镜头各 8 拍，最后一镜延展至 130 秒。每帧固定两次原生分辨率采样，快门 0.2 帧，帧率 60 fps。保留动态画面上的核心信息，逐句字幕单独提供 data/zh-CN.srt，避免播放器自动显示时挡住图形和数字。画面中薯片销量、系数和正负 0.7 为讲解示例，交易日期和量级单独对照 sources/references/report-v003.md。
