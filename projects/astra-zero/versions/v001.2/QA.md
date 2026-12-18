# 配音开场 · v001.2

[开场预览](outputs/ASTRA_ZERO_001_V001_R002_001_opening_v001.2.mp4)已登记为 review。用户已选定本地女声 Serena 和旁白速度 1.2 倍。正片曲目、时长、最终音画与发布待确认。

- 1920 × 1080，H.264，30 fps，每帧四次时间采样，共 1,299 帧。画面 43.30 秒，混音 43.28 秒，差 20 毫秒。全片解码通过，AAC 包与制作混音一致。
- [音频检查](runs/QA-audio.json)覆盖 11 条语音及字幕。每句独立采用 atempo 1.200，未改音乐速度。成片综合响度 −16.0 LUFS，真峰值 −1.7 dBTP。逐段试听成片，检查了金额、英文名、末句停顿。字幕为独立 SRT。
- [逐帧时间检查](runs/QA-timing.json)覆盖所有帧。六处亮暗转换与计划位置相差最多 31.15 毫秒。查看了各镜头及最后问题出现前后的抽帧。
- [播放检查](runs/QA-playback.json)使用 macOS AVPlayer 静音从开头播放至 43.26 秒，五次跳转均恢复正常播放，未记录错误。
- npm run check、npm test（12 项）、npm run verify、npm run verify:source 和本版本 verify:media 均通过。全库另有七份历史输出按已有的移除回执跳过，本版成片已实际核验。
- [四人试听记录](provenance/cast.json)与[本版使用的原始台词](provenance/takes.json)分别留存。其他试配和听感参考均未进入成片。人类审片待进行。
