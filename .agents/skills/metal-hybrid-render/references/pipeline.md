# 混合光追接入

高速版和低速版的选择及快门实现见[两档接入与验证](modes.md)。下列路径相对仓库根目录。旧作品作为只读实现参考，具体素材留在各自作品内。

| 需求 | 已验证的工程入口 |
|---|---|
| 比较路径追踪、原生实时与低分辨率重建 | `projects/starship-fpv/versions/v001.13/production/` 下的 `render.mm`、`hybrid.metal`、`benchmark-reference.mjs` 与 `application.mjs` |
| 计算着色器追踪，连续长镜头 | `projects/starship-fpv/versions/v001.15/production/` 下的 `scene.h`、`scene.metal`、`render.mm`、`hybrid.metal` |
| 原生 4K60 高速版，运动快门与完整章节 | `projects/spacex-fleet/versions/v001.10/production/` 的 `film.mm`、`MetalShutter.metal`、`studio.metal` 与 `export.mjs` |
| 已中断的低速版，供查阅多次曝光实现 | `projects/spacex-fleet/versions/v001.9/production/film.mm` 和 `studio.metal`，保留原有记录 |
| 片元光追、装配动画、多个硬切镜头 | `projects/spacex-fleet/versions/v001.8/production/` 下的 `acceleration.h`、`optics.metal`、`surfaces.metal`、`studio.metal`、`film.mm` |

## 场景与可见性

- 计算路径先光栅化主体的图元编号、透视正确的重心坐标与反向深度。用该深度限定其他实例的最近命中。光栅和光追共用法线、局部点、变换与材质解码。对近距离曲面同时检查深度与重建的世界坐标。仅轮廓一致时仍可能有插值误差。可检查旧版 `hybrid.metal` 的 `heroVertex` 与 `checkVisibility`。
- 片元路径对首命中直接着色。刚体按骨骼分组建 BLAS，TLAS 逐帧应用实例矩阵。拆解变形共用顶点位移函数，按快门采样更新位置和法线，拓扑不变时可 refit。排除塌缩的隐藏实例。对 GPU 地址间接访问的缓冲和加速结构声明 useResource。确认相同模型的多个实例没有共享错位的动态缓冲。
- 阴影、接触遮挡和光泽反射可分别取样。沿法线加位置相关的小偏移以抑制自遮挡，避免偏移大于表面细节。先检查线性 HDR，之后检查色调映射和编码。强动态阴影、移动的小亮点或透明气体适合独立遮罩。

## 原生 MetalFX 接口

将所需模板放入新版本内，按版本绑定哈希。编译 Objective-C++ 时使用 `-std=c++20 -fobjc-arc -framework Foundation -framework Metal -framework MetalFX`。将 `MetalGuides.metal` 加入库。默认不插帧，输入和输出尺寸一致。低分辨率模式另配尺寸、运动比例和像素偏移，并标出实际渲染分辨率。

1. 每条连续镜头流维护一个 `hybrid::History`，调用 `prepare(device,width,height)`。准备反向深度，观察空间沿正 Z。约定相机稳定投影矩阵的 clip.w 为视空间 z，clip.z 为近裁面距离，已计入镜头偏移。像素抖动 x 向右、y 向下为正，传实际几何投影位移。若采样移动的是射线，投影位移符号要反过来。
2. 将同一物体局部点复用上一帧姿态与形变重新投影。用稳定的前一帧像素减当前帧像素，排除抖动。物体重排、切镜、跳转、回绕或镜头切换时重置，首帧运动写零。需要预热时固定首姿态，仅更换采样序号。多镜头可在不带历史的首帧先使用高采样结果。任意时刻需要复现有历史的帧时，从该镜头起点顺序预滚。
3. `buildGuides` 输入 0 为 HDR 线性和，1 为世界法线 xyz 和粗糙度，2 为基础色 rgb 和金属度，3 为运动 xy、反射命中距离与正向深度（米）。辅助缓冲清零。计算缓冲 0 为 float4，依次填颜色归一化系数、近裁面米数、重置标志、最低响应遮罩。按需对高亮、遮挡变化和火焰提高响应。超出模板约定的多层材质需要输出真实漫反射色和镜面色。
4. 用 `history.bindOutputs(encoder,4)` 绑定 4 至 13，按完整输入尺寸分派。结束编码器后，在同一命令缓冲调用 `history.encode(cmd,frame,cut,view,projection,jitterPixels,reset)` 取得 HDR 纹理。先完成依赖该纹理的工作再复用历史。使用全局资源时，待 GPU 完成后在自动释放池内释放 scaler，避免进程退出时静态析构顺序出错。
5. 低速版多次曝光时，先在线性空间求平均，取中心附近的几何引导，限制历史修正幅度。高速版单次采样使用运动向量与深度拒绝实现快门。避免在已积分的场景再模糊一次。发光、曝光、文字和章条的检查须覆盖真实输出尺寸。

## 测速

`gpu_ms` 取命令缓冲完成后的 GPU 结束时间减开始时间。多命令缓冲时记录实际覆盖区间。`wall_ms` 的起止点须写明。脚本以串行每帧墙钟时间之和计算吞吐，异步并发应另用整批提交到末帧完成的总时间。按固定帧表比较，保留首帧、硬切与慢帧证据。

## 直接运行

已接入本工作区的飞行器 720p 监看版本提供以下入口。它要求该作品已登记的本地三维输入、Node 依赖和有 MetalFX 的 macOS。仅打开实时窗口时需要 ffplay。音乐模式还需要 ffmpeg 和已登记原音轨，按采样点截取对应片段，在内存中同步试听。播放端以声音为时钟，设备负载过高时可丢弃预览视频帧。基准测试不打开窗口，测量的是渲染器向无阻塞输出端写出图像的能力。用空格暂停窗口，S 看下一帧，Q 关闭。

```sh
p=projects/spacex-fleet/versions/v001.8/production
node "$p/preview.mjs" --list
node "$p/preview.mjs" first ignition hot stage
node "$p/preview.mjs" --music constellation hot release launch ascent stage
node "$p/preview.mjs" --bench first ignition array ceramic hot clasp
```

将最后一条输出的 measurements 路径传给 timings.py。此例每帧 wall_ms 从准备该帧视图至 GPU 完成，写到输出管道、编码与播放器等待在计时区间外。这组测试共取六个镜头的 379 帧。移植到其他影片时改用目标工程的镜头和时间，不复制本例的章节、资产或缓存。

## 最小光线测试

[MetalVisibility.metal](../assets/MetalVisibility.metal) 使用 Metal 的实例加速结构。将源文件加入着色器库，在片元或计算着色器上绑定顶层加速结构并对所有间接使用的底层结构声明读权限。几何限不透明三角形。按命中实例与三角形读取顶点，重心权重依次为 `(1-x-y,x,y)`。非等比缩放须用逆转置矩阵变换法线。查询原点沿法线略作偏移，方向单位化。阴影传 `anyHit=true`，只读 `found`，有限光源的 tMax 为到光源表面的距离。镜面反射保留默认最近命中，未命中时自行采样环境。

[测试着色器](../scripts/check-rays.metal) 使用世界坐标中距原点 2 米的实例。涵盖最近命中、遮挡、射程上下界、掩码、缺失交点，以及从内外、侧向、背面、与斜边平行等方向穿过锥体和被固体截断的情形。探针使用计算着色器，作品本身要另测片元光追、时序编码、实际快门和媒体输出。


## 长时间 GPU 作业

- 多次曝光的累加纹理、引导缓冲与动态几何要在命令缓冲之间保留。用作业中最昂贵的遮挡、粒子和拆解片段试测单次耗时。时间积累按样本拆开，原生时序历史只在完整帧结束时更新。单次提交超时会中断成片导出。保留失败证据，按项目规则停止。
- 大幅拆解后，原来紧密的三角形分组可能产生很多相互重叠的包围盒。只刷新边界会让射线遍历变慢。记录上次建树时的形变参数，按实测结果选择一次重建。顶点来源、实例身份、姿态与形变参数都一致才复用已变形的几何。
- 分批计时在标准字段后追加 `submissions,peak_pass_ms`。gpu_ms 取各串行提交 GPU 时间的和，peak_pass_ms 取其中最大值。timings.py 会检查两列的数值范围。对并发提交需单独报告并行区间与整批墙钟耗时。
