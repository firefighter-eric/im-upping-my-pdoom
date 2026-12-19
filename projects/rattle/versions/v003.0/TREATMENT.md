# Rattle · 第八个「加油」是哪儿来的？

v003.0 采用对话中确认的第六版口播，实际用词保存在 data/voice.json 和 data/zh-CN.srt。根据本版重新制作的普通话旁白，片长 69 秒。1280 × 720，30 fps，四次时间采样，快门 0.2 帧。仅制作完整审看样片。旧的两个版本及其输入原样保留。

## 视觉与镜头

参考仓库本地 I’m Upping My P(doom) 10.5–13、22–24.5 和 44–46.5 秒半秒序列与固定快照 bdbad537a7b7af3213475651774030c47568c181 中 loss、hook、spacetime 的组织方式。图线变成地形，重音推动整幅数字，视角沿涡旋下降。沿用 v002.0 的芯片、检查镜、仪表和线框，针对新语音重排。新设计的隧道、球场、复制机、终点和证明双轨共享同一种橙色信号。无原片音画输入。

- 片头同时呈现验证与测速。官方解压初测按 AMD EPYC 9R45、热进程、42 个整文件、完整 zlib、rattle-faster 对 libdeflate 1.26 的吞吐量口径。1.51 倍不外推到所有程序。资料绑定 research 输入及原始项目 [初测](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/examples/zlib/benchmark/README.md)。
- 路径进入压缩流，穿过数据隧道，七张弹幕票飞出。跑道终点始终固定。由单次复制切换为整段翻倍。旁白八个处停乐、撞线，倒带后最后一轮取已有数量和缺口的较小值。阶梯按 1、2、4、7 上升，阵列实际生成 701 个单元。最后以参考解法和优化版的结果对应收束，回到未来的两问。
- 原理演示的越线是假设的错误。复制轮数减少不能推出官方测速数字。用系统 zlib 验证两段压缩流。有限检查覆盖 1 到 65536 个目标，见 provenance/check.json。没有运行 Rattle。最后的两条流说明 [示例的契约](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/examples/zlib/zip/src/lib.rt#L43-L50)，输入有效且输出空间充足时与参考解法逐字节相同。

## 制作和证据

复用项目共享的本机 Qwen3-TTS CustomVoice 8bit，Serena 预设，24 段独立配音。版本、提示、速度与音频哈希见 data/voice.json 和 provenance/takes.json。原创 120 BPM 合成配乐、新版音效和停顿见 production/score.py。MLX Whisper large v3 turbo q4 对干声离线核对，原始候选保留在 provenance/asr.json。英文专名的转录按开源项目拼写校正。声线和口音随分段略有变化，八个的语气特意突出。旁白、节拍与动作见 data/storyboard.json。时间为估计值，另设切镜前后的留白。音频从本版完整 AAC 零秒开始复制。

使用 production/check_story.py、voice.py、score.py --seal、asr.py 和 captions.py 生产素材与时序。以 production/index.mjs 封存数据，production/export.mjs 单次导出，production/qa.py 从仓库根目录抽查编码时间戳和画面。AVPlayer 播放测试使用 production/playback.swift。状态以 manifest 与 runs 为准。声线授权与作品权利为 TBD，尚未进行人工批准。
