# 两档接入与验证

档位控制生成每幅主画面的方式。监看分辨率、交付分辨率、编码器和播放帧率单独指定。两档都能使用 Metal 三角形光追、原生 MetalFX、体积光锥、光照命中测试和高精度材质。档位变化会影响画面。不要在同一次成片任务中途拼接不同档位的画格。

## 高速版 fast

适合直接出片和需要频繁预览的工作。复用《追焰》的单次曝光与运动快门。每个输出时刻绘制一次主场景，插图视口可独立绘制。60 fps 就按 1/60 秒求值每一个时刻，音乐原速和镜头变速曲线相互独立。

1. 把 [MetalShutter.metal](../assets/MetalShutter.metal)、[MetalGuides.metal](../assets/MetalGuides.metal)、[MetalHistory.h](../assets/MetalHistory.h) 及可选的 [MetalExposure.h](../assets/MetalExposure.h) 复制到目标版本。登记代码哈希。检查设备具备所需的光追和时序降噪能力。
2. 先用目标几何和加速结构渲染主画面。按材质预算追踪主光及轮廓光可见性、接触遮挡和反射。在本帧用深度、法线及材质引导过滤随机照明，再提交一次原生 MetalFX。参阅[时序约定](pipeline.md#原生-metalfx-接口)。为切点和跳转准备可单独使用的清晰首帧。
3. 把当前帧与降噪结果按响应遮罩混合。保留明亮喷流、细小粒子与快速位移。利用反向深度和相邻像素速度拒绝遮挡错误，在**未加文字的线性 HDR** 上执行运动快门。最后调色、叠加文字与进度条。
4. 运动向量使用去抖动的前一帧像素坐标减当前帧像素坐标。采样间距已经是一个输出帧。着色器沿轨迹对称取样，最多 25 个颜色位置，速度上限 96 像素再乘快门比例。0.40 帧相当于 144° 快门。遇到深度跳变，先分别检查双线性覆盖的四个像素，再按通过的权重混色。停顿、硬切、跳转和物体身份变化需要区别处理。连续停顿保留历史，后三种情况清空历史且当前帧跳过快门。透明火焰没有刚体速度时保护火芯和轮廓，逐帧核对。
5. 复核快切两侧、管线、电池片、喷管口沿和逆光运动。过度拖影优先查方向、单位、反向深度、重复模糊和跨镜头历史。运动快门无法补回前后帧从未采到的背面或完整的旋转轨迹。

## 低速版 slow

适合需要准确显示旋转、遮挡变化或颗粒在快门内的轨迹，且允许高采样预算的情况。沿用实际镜头、光锥、色彩和输出帧表。在同一输出帧内渲染多个时刻。先测 4、8、16 次曝光的收益，根据预算固定正式参数。

1. 用 [MetalExposure.h](../assets/MetalExposure.h) 配合 [MetalExposure.metal](../assets/MetalExposure.metal)。每个时刻重新计算相机、世界矩阵、形变、加速结构与火焰。不得反复加同一帧。慢速版名称只指渲染耗时，电影播放速度不变。
2. 第 i 个样本的时间偏移为 `((i + 0.5) / N - 0.5) × fraction / fps` 秒。所有样本属于同一镜头。时间限制在该镜头有效区间。运动引导取最接近中心的样本，或独立计算帧中心姿态。
3. 按时间顺序将 HDR 加到同尺寸的 RGBA32Float 临时纹理。第 0 次忽略旧值，最后一次把均值写到 RGBA16Float。此时 `buildGuides` 的颜色系数为 1。若改用保留总和的旧实现，系数才为 `1/N`。该帧只提交一次 MetalFX 更新，关闭运动矢量模糊。文字、进度条和音频均不参与曝光累积。
4. 对高代价场景按曝光或共用投影的区域分批提交，保持各次提交间的 HDR、引导和动态缓冲有效。见[长时间 GPU 作业](pipeline.md#长时间-gpu-作业)。

## 可复用接口

在 Objective-C++ 文件引入 `MetalExposure.h`，选一个计划。用 `plan.kernel()` 从 Metal 库创建计算管线。每个方法负责绑定和分派，调用方设置对应的管线，结束编码器并保证资源生命周期。模板用 8 × 8 线程组，要求设备支持该纹理格式及访问方式。

```objective-c++
// fast. One centre view has already been rendered and denoised.
auto plan=hybrid::Exposure::fast(.40f);
auto e=[cmd computeCommandEncoder];
[e setComputePipelineState:motionPipeline];
plan.motion(e,sharp,history.fx.motionTexture,history.fx.depthTexture,
            shuttered,jitterPixels,reset);
[e endEncoding];
```

```objective-c++
// slow. renderSample is supplied by the version's scene renderer.
auto plan=hybrid::Exposure::slow(16,.40f);
for(unsigned i=0;i<plan.samples;++i) {
    double t=seconds+plan.offset(i,firstInShot)/fps;
    renderSample(cmd,t,i==plan.guideIndex(),scene);
    auto e=[cmd computeCommandEncoder];
    [e setComputePipelineState:integrationPipeline];
    plan.integrate(e,i,scene,sum,mean);
    [e endEncoding];
}
// Build guides from mean and the centre sample, then update history once.
```

| 内核 | 缓冲 0 | 纹理槽，从 0 顺序排列 |
| --- | --- | --- |
| `motionShutter` | float4，光栅偏移 x 和 y、快门比例、重置标志 | RGBA16Float 清晰画面、RG16Float 运动、R32Float 反向深度、独立 RGBA16Float 输出 |
| `integrateExposure` | uint2，样本序号、总数 | RGBA16Float 单次曝光、RGBA32Float 读写总和、独立 RGBA16Float 均值 |

两档的输入、输出和引导都按同一实际像素尺寸分配，MSAA 先 resolve。相机抖动以右和下为正，以像素为单位。屏幕深度为 near / viewZ，背景清零。只发射主场景有意义的光线。额外光线、插图、空间抗锯齿和体积步数由对应作品登记。

## 在本仓库复核

[设备检查](../scripts/probe.sh)只生成短期测试数据，覆盖三角形、光锥、时序重置、亮点的水平及垂直运动、反向前景的遮挡拒绝、首帧与零快门旁路、16 次线性曝光求平均和下一帧清零。它还检查两档着色器能在本机编译。片元路径和全片仍需单独验收。

```sh
s=.agents/skills/metal-hybrid-render/scripts
sh "$s/probe.sh"
p=projects/spacex-fleet/versions/v001.10/production
node "$p/preview.mjs" --list
node "$p/preview.mjs" --bench first ignition array ceramic hot clasp
node "$p/preview.mjs" --bench --native hot
```

上面两个测速依次为 720p 监看和高速版原生 4K 输出到空设备，都跳过编码。根据命令返回的 measurements 字段定位逐帧日志。对应制作实现见 [高速版](../../../../projects/spacex-fleet/versions/v001.10/production/film.mm) 和 [低速版](../../../../projects/spacex-fleet/versions/v001.9/production/film.mm)。低速版原任务已按用户要求中止，只读复用先前的独立压力测试。影片制作版本保存了当时的运动快门。项目模板在此基础上增加了轮廓双线性覆盖区域的逐像素遮挡检查。新项目只继承算法和所需模板。

在同一台 M5 Pro 上用同一段 33 机点火的原生 4K60 帧表做过逐帧对比。两个测试覆盖第 4085 至 4156 帧，共 72 帧。高速版使用一次中心曝光、单次镜面反射及运动快门，低速版使用 16 次真实曝光和最多两次镜面反射，两档均为 4× MSAA。下列命令直接读取已有记录。

```sh
v=projects/spacex-fleet/versions
python3 "$s/timings.py" "$v/v001.10/runs/stress4k-times.csv" --count 72 --target 60
python3 "$s/compare.py" --target 60 \
  --slow "$v/v001.9/runs/stress4k-times.csv" \
  --fast "$v/v001.10/runs/stress4k-times.csv"
```

[对照工具](../scripts/compare.py)逐行检查帧号、切点和重置，再计算每帧耗时之比。这里的平均墙钟时间从 9,657.018 降到 322.671 毫秒，约 29.93 倍。计时截至 GPU 完成，管道写出、完整封装和验收另计。只有部分重叠时可加 `--prefix 1504` 比较相同开头的 1,504 行。比较前另外核实机位、尺寸、输入、精度、预热与计时边界。此前[《追焰》266.8 倍](../../../../projects/starship-fpv/versions/v001.13/QA.md)的基线为原路径追踪，比较的是 720 × 1280 的 360 帧，不能用于预测另一部作品的 4K 全片耗时。

## 只改片尾或某个镜头

选择档位之前先划定受影响的时间段。已交付影片保留原件，在新版本中记录上一版的输出 ID、路径、SHA-256、帧号区间、原始音轨和变更内容。局部更新也使用原有的两档，制作范围独立记录。

1. 在未经改动的 HEVC 或 H.264 画面中，确认帧间依赖和时间基。前段无 B 帧且拼接点前不引用将被替换的帧时，可以复制到新镜头前一帧。替换段从独立关键帧开始。中段改动后的旧画面要从能独立解码的边界恢复。对开放 GOP、交叉淡化、B 帧、运动快门跨界和时域历史，向外扩展到最近的安全边界。
2. 复用原片机位、色彩、分辨率、音频和章节。按全片的绝对帧号求值。硬切处清空时域历史，连续镜头则预滚到历史稳定后仅输出目标区间。先试拼少量边界帧并完整解码。检查编码配置、色彩标签、PTS、DTS、关键帧和时长，不能假设不同编码器的比特流能互换。
3. 正式拼接只封装一次，复制原音轨。逐包比较保留区间的编码数据、显示及解码时间戳、持续时间和包数。逐帧查看接缝和修改区域，并对交付文件完成全片解码、注册与播放检查。验证可能通读整片，计时要和局部渲染分开报告。
4. 实现例见 [SpaceX 飞行器图鉴 v001.11](../../../../projects/spacex-fleet/versions/v001.11/production/export.mjs)。该次最后一个硬切在第 5621 帧，编号从 0 开始。前 5621 帧直接复制，只渲染最后 216 帧。完整输出保留 5837 帧、4189 个 AAC 包和 11 个章节点。这里的帧数和时间基只对这次制作有效。
