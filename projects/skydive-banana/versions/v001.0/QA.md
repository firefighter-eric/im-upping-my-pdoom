# SKYDIVE_001_V001_R000_001 · 2026-12-16 · review

- FFmpeg 8.1.2 全片解码通过。视频 1645 帧 / 60 fps，配乐 27.415 秒与原 MOV 等长，画面末尾多 1.667 ms。AAC 包一致，配乐 -16.7 LUFS、-1.5 dBTP。
- AVPlayer 静音实播及三次跳转无错误，见 runs/playback.json。已抽查成片第 0 起算 40、338、444、620、770、928、1030、1550 帧。人工听审、整片批准及录屏内第三方画面权利待确认。
- check、12 项测试、verify 和本版本 verify:media 通过。桌面原件 SHA-256 与 provenance/originals.json 一致。
- outputs/cover.jpg 取自本片 3.1 秒，FFmpeg scale=1920:1080，q:v 2，SHA-256 a15916961c6a1e8ee6737ffece3d1a52755991bae6c143f9d46ac2888f82dc42。
