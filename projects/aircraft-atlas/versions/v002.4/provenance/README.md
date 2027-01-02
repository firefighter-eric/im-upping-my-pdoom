# 4K 原始画面与色彩标记

本版仅有一次完整三维画面渲染。H.264 画面和 AAC 音频均已通过逐包核对。已登记的 [MP4](../outputs/AIRCRAFT_ATLAS_V002_R004_001_main_v002.4.mp4) 与首次封装使用相同的画面、声音和章节。首次封装已按用户要求[清理](../../../provenance/video-cleanup-2027-01-02.json)。目录中的运行回执与历史脚本保留原状。

在版本目录运行 `node provenance/verify-first-mux.mjs` 可复核两份 MP4 的 SHA-256。程序使用[封装头差异](first-mux-metadata.json)在内存中还原首次封装头，读取成片中相同的 446,440,981 字节媒体数据，不生成视频副本。运行 `node runs/verify-delivery.mjs` 可核验已登记的 4K 影片与交付记录。

## 制作顺序

1. [快速光追原始记录](../runs/RUN_20270102093324332_ATLAS.json)记录了 5,837 帧的完整输出。第一次封装指定了 BT.709，检查时发现矩阵为 BT.709，色域和传递曲线仍标为未知。检查停止并保留了失败状态。[原封装的播放检查](first-mux-playback.json)与成片的播放检查分开保存。
2. [封装记录](../runs/RUN_20270102095124587_ATLAS_PACKAGE.json)中使用 FFmpeg 的 `-c copy` 和 `h264_metadata` 配置参数集，并在 MP4 中写入 nclx。封装完成后，记录程序用了超出作用域的变量 `k`，因此这份检查记录仍标记为失败。该程序仅作历史取证。
3. [独立验收](../runs/RUN_20270102095231596_ATLAS_VERIFIED.json)读取两份已有文件。逐一比较 H.264 的 5,837 个包、AAC 的 4,189 个包及 21 章的元数据。完整解码、时长和切点核对通过后，将首次封装原样移入本目录，带标记的成片放入 outputs 并提交登记。清理前再次运行了 `node runs/verify-package.mjs`，此历史检查依赖当时在场的两份影片。
4. [已登记影片的播放检查](../runs/playback.json)与[逐帧检查](../runs/inspection.json)均针对带完整色彩标记的 MP4。成片大小增加 19 字节。

## 后续版本的编码检查

本机 FFmpeg 8.1.2 上用两帧 320 × 180 RGBA 测试图复现了初次封装的标记缺失。测试中将下列滤镜链放在视频编码前，ffprobe 可读到三个 bt709 字段。

```sh
-vf "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p,setparams=range=tv:color_primaries=bt709:color_trc=bt709:colorspace=bt709"
```

继承到新草稿时，可在保留输出端色彩参数的同时使用上述链并先验证小样。此处的测试图与本次成片的画面无关。已绑定的原始制作代码维持执行时状态。
