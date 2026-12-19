# Rattle · 从测试到数学证明

v004.0 以开源新闻引出证明。目标为 90 秒左右的中文科普样片，按配音与有意留白定在 91 秒。1280 × 720，30 fps，四次时间采样，快门 0.2 帧。没有输出更高分辨率版本。上一版样片原样保留。

## 叙事依据

- [Rattle 初版](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/README.md) 是开源研究预览。程序员或 AI 可以写契约和证明，由工具核对推理。方法已有历史，这里强调模型可以分担写证明的工作。不宣称数学已解决、所有程序能自动获证或测试可以取消。资料见清单的 research 输入。
- 一亿次是设问。教学程序从一个词开始，每次把整段复制一遍，数量首次达到或超过目标就停。测试输入刻意选取二的幂。实际重复产生的 1,048,576 个词通过，目标 7 却得到 8。这个反例说明非穷尽测试的局限。并非 Rattle 真实故障。
- 正整数目标 n，已有 k 份。k < n 时再抄 min(k, n−k) 份，每轮至少增加 1，始终不超过 n，所以最终恰为 n。目标为 1 时无需循环。假设无限制的数学整数和足够存储，计数及内容都按同一词复制。示意图过渡到任意 n。provenance/check.json 记录系统 zlib 的四声和七声解压、朴素复制的六组输出与修正算法的 65,537 次有限检查。推理与有限检查分开，本地未运行 Rattle。
- [解压契约](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/examples/zlib/zip/src/lib.rt#L43-L50)在输入有效且输出空间足够等约定下，与参考解码器输出逐字节相同。[吞吐量初测](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/examples/zlib/benchmark/README.md)独立说明，AMD EPYC 9R45 热进程、42 个整文件、完整 zlib，rattle-faster 相对 libdeflate 1.26 为 1.51 倍。非独立复测，不推断数学证明本身提速。

## 视觉与声音

延续 v003.0 的橙白印刷、机械图解和球场。参考上版对本地 P(doom) 10.5–13、22–24.5、44–46.5 秒的连续观察和 bdbad537a7b7af3213475651774030c47568c181 的 loss、hook、spacetime 动效机制。使用多层轨迹、随数字改变的场景尺度、冲击停顿和反复出现的纸带。未取用参考作品的音画。双页开场，计数器从一亿转向下一次，样本记录、翻倍反例、等距数轴、共用边界、自动排版与结尾双页互相呼应。分镜见 data/storyboard.json。转场和打击乐共享 120 BPM 的时基，字幕按说话时间分组，语义动作优先跟随数字与重读。

Qwen3-TTS 1.7B CustomVoice 8bit，Serena，本地 MLX。32 个选用的语音片段中，第 6、10、17、18 句用 b 录次。参数、逐句提示和源文件哈希见 data/voice.json、provenance/takes.json。合成乐及音效由 production/score.py 制作，data/score.json 存储选定录次的停顿调整和速度。原始录次单独保留。混音封存后，继承的父版 score.json 阻止最后一项元数据独占写入，已按实际脚本参数与 32 个选定录次核对后重建本版本的 score.json。未重复生成音频。ASR 交叉检查用本地 MLX Whisper large v3 turbo q4，原始估计见 provenance/asr.json，音近字、英文专名、数字按原稿与试听核对。分句的语气和音色有变化。成片完整复制本版 AAC。

生产与验收脚本在 production 目录。以混音时间零秒为原点。清单与 runs 绑定本版文件，不作人工批准或发布授权。素材权利 TBD。
