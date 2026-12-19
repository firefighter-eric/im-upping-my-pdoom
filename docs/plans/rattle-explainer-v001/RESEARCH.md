# Anthropic 为什么要做 Rattle？从一张照片讲清 AI 代码怎么验

**调研初稿 · 2026 年 12 月 19 日 · [一分钟口播](SCRIPT.md)**

**结论**　Rattle 最值得讲的地方，是让写程序的人和 AI 先说清楚程序必须做到什么，再交出一份机器能检查的证明。Anthropic 还把验证工作推进到了编译器后端，试图确保那些为了跑得更快而做的改动，也守得住同一份承诺。真正难交给机器的判断是，承诺写全了吗？

这次核对了用户提供的量子位文章、Anthropic 首次公开的仓库及示例源码、开发者答疑、前序研究和外部报道。性能数据均为作者初测，本文复核了表格、算术和测试口径，未在本地编译或独立复跑。口播中的一万张照片是思想实验。

## 一、这门语言是谁做的，为什么现在做

[首个公开提交](https://github.com/anthropics/rattle/commit/3237c1496bb7566637d2bacf51c67d8c984d4e56)记录于 2026 年 12 月 17 日 18:59 UTC，换算北京时间为 12 月 18 日凌晨 2:59。Sujay Jayakar 在[开发者答疑](https://news.ycombinator.com/item?id=50954454)中确认，他和 Ben Driscoll、Rohan Yadav 一起创建了 Rattle，提前公开是为了交流研究思路、收集反馈。[日本技术媒体 gihyo.jp](https://gihyo.jp/article/2026/12/rattle-research-preview)也核对了三人的身份。标题用“Anthropic 开源新语言”有依据，写成“Claude 自己发明了编程语言”缺少证据。

[仓库首页](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/README.md)将它定位为类 Rust 的系统编程语言和研究预览。代码原则上遵循 Apache 2.0，个别目录另有说明。公开仓库标明不维护、不接收贡献，团队仍在[征集对后续迭代的意见](https://news.ycombinator.com/item?id=50955111)。两件事可以同时成立。当前版本有已知缺陷，官方明确建议避免投入生产。

**AI 在这里改变了什么？** 给程序写数学证明很费工夫。Anthropic 和 Theorem 在 2026 年 10 月的[另一项研究](https://www.anthropic.com/research/formal-verification)中报告，Claude 为 123 个开源库的 239 个入口完成了有限条件下的防崩溃证明，证明文本合计约 1.8 亿行。那次用的是 RISC-V 和 Rocq，限定输入大小、内存与运行环境。它说明模型能承担大量写证明的工作，也说明“不会崩溃”和“输出正确”之间还有距离。这组数字不能当成 Rattle 的成绩。

Rattle 把这种分工推进到日常编程工具里。[AnTT 的设计文档](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/antt/README.md)明确讨论了由智能体编写大部分代码的项目。它在一些自动推断步骤中优先选择结果更可预测的算法，有时需要多写标注，还能按声明并行检查、复用缓存。项目提供了[给编程智能体的操作指南](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/skills/rattle/SKILL.md)。没有证据支持“人类读不了”“只准 AI 写”或“所有示例都由 Claude 独立完成”。

## 二、第一万零一张照片，和前一万张有什么区别

假设把一张照片当作一串字节做无损压缩。解压后看着一样还不够，拍摄时间、定位信息甚至人眼看不出来的一处数据变化，都可能让文件和原件不同。这里讨论的是完整文件的往返，和把照片重新编码、降低画质是两个问题。

| 验证方式 | 实际能回答的问题 |
| --- | --- |
| 拿一万张照片逐张比较 | 这批照片往返后，每个字节都一样吗？ |
| 写出并验证往返规则 | 在规定的前提下，对任意输入，先压缩再解压，返回的数据都等于原数据吗？ |
| 再问文件中途损坏怎么办 | 这已经换了问题。要看程序对无效输入、错误码和可用空间分别承诺了什么。 |

[往返函数的源码，第 11 至 20 行](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/examples/zlib/round_trip/src/main.rt#L11-L20)写明了这个性质。简写为 **解压（压缩（原数据））＝原数据**。这里有资源和运行环境假设。它也没有承诺压缩包一定更小，更没有承诺传输途中被改坏的数据还能复原。

### 为什么三种写法可以共用一份证明结论

团队先写了一个约 500 行、重在清楚的参考解码器，作为判断“正确解码”的标准。然后分别实现了从 lean-zip 移植的算法、更快的算法，以及部分使用手写 AVX-512 汇编的版本。[官方示例说明](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/examples/zlib/README.md)列出了它们共用的契约和各自的证明。

1. 压缩端保证输出的字节交给参考解码器，能还原输入。
2. 解压端保证对有效数据，只要给足输出空间，结果与参考解码器一致。
3. 两条相接，就能推出往返后内容不变。换掉底层算法时，新算法需要满足同一份契约。调用者不用为每一种底层写法重做推理。

这比单说“用了数学”更有意思。压缩算法会猜哪里存在重复，猜得不够好，文件可能更大。真正写出“复制前面这段”的指令前，必须确认那段字节确实和原文匹配。**可以允许算法猜得不够省，不能允许它猜错内容。** [实现与证明的分工](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/examples/zlib/README.md#the-algorithms)

### 一个容易被忽略的细节，为什么坏文件也能报空间不足

[解压函数的契约，第 43 至 50 行](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/examples/zlib/zip/src/lib.rt#L43-L50)对三种返回值的承诺并不对称。下表假设函数正常返回，且“有效”按示例的参考解码器判定。

| 输入 | 契约允许的返回值 |
| --- | --- |
| 有效，输出空间够 | 成功，结果与参考解码器逐字节一致 |
| 有效，输出空间不够 | `TooSmall`，缓冲区太小 |
| 无效 | `Invalid` 或 `TooSmall` |

为什么会这样？设想压缩数据最后的校验值坏了，调用者只给了很小的一块输出空间。函数可能先把空间用完，尚未检查到最后的校验值。源码中也确实先解压，再核对末尾校验值。[对应代码，第 58 至 62 行](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/examples/zlib/zip/src/lib.rt#L58-L62)

所以收到 `Invalid` 可以判断数据无效，收到 `TooSmall` 却不能反推数据有效。这是接口明确允许的结果，不能据此断言工具把坏文件当好文件，也不能说团队发现了一个验证漏洞。随附的命令行工具遇到空间不足会扩容重试，和底层函数的单次调用要分开看。[官方说明](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/examples/zlib/README.md#from-functions-to-executables)与[外部解读 XenoSpectrum](https://xenospectrum.com/en/anthropic-rattle-verified-zlib/)相互印证。

如果产品要求一次调用就能认出坏文件，团队还得强化契约，必要时改变实现，再证明新要求。**只把一句话加到需求文档里，程序不会自动获得这种能力。** 这就是口播结尾要交给观众的判断。

## 三、从一句要求到处理器指令，中间发生了什么

| 环节 | 谁做什么 | 以“读取列表第 i 项”为例 |
| --- | --- | --- |
| 写契约 | 人或 AI 写明调用前提 `requires` 和返回保证 `ensures` | 下标必须在范围内。返回的必须恰好是第 i 项。 |
| 生成待证明的命题 | Rattle 把源码转成编译器内部表示 MIR，再把契约落实到对应操作 | 每个调用者都要证明下标合法，读取函数要证明没有读错位置。 |
| 检查证明 | 工具能自动解决一部分，复杂情况可由人或 AI 补证明，AnTT 按形式规则核查 | 仅证明没有越界还不够。一直返回第一项，也可能从未越界。 |
| 检查编译结果 | 已验证的编译器后端建立从 MIR 到可执行字节的语义联系，用 x86 和 Linux 的数学模型描述执行 | 优化掉多余的边界检查后，仍然要保留契约要求的行为。 |

这个例子来自[官方首页的列表访问函数](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/README.md#overview)。[语言指南](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/docs/GUIDE.md)还解释了程序、规范和证明如何分别存放。形式化验证的关键是检查推理能否成立，不靠另一个模型读完后说一句“看起来没问题”。证明没通过也可能是推理还没补全，不能直接判定程序有错。

**为什么借鉴 Rust 又另起一门语言？** Rust 已经有所有权和借用检查，能在安全代码中排除许多内存错误。即使一本相册从来没读越界，也可能把每个人的照片都显示成第一张。Rattle 把“读到的到底是哪张”这类功能要求和证明工具接进语言。作者还希望保留直接操作内存、写内联汇编的能力。[作者解释设计出发点](https://news.ycombinator.com/item?id=50957144)及[两种语言的分工](https://news.ycombinator.com/item?id=50955457)。

这条路线有长久的前史。[Verus](https://verus-lang.github.io/verus/guide/) 已经能对 Rust 代码做功能正确性验证，[CompCert](https://compcert.org/) 已经研究如何证明编译器保持程序行为。Rattle 的看点是把类 Rust 的系统编程、可供智能体使用的证明语言、优化后端和机器模型放进同一个项目。[作者也明确提到 Verus 和 RefinedRust 的影响](https://news.ycombinator.com/item?id=50955638)。

## 四、原文里的性能数字，哪些可以保留

**“编译快十倍”需要改。** [项目首页](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/README.md)把调试构建速度达到 Rust 的 10 倍、增量编辑到二进制低于 100 毫秒列作目标。初版公开材料不足以把它们写成普遍实测结果。官方还说优化后端可与 LLVM O3 竞争，两个应用示例无法代表所有负载。构建编译器本身的[自举流程](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/README.md#building-from-source)需要数小时，那是另一项工作，也不能用来反驳增量构建目标。

**“解压约 1.6 倍”能追到原图，但有两种口径。** 对照对象都是 libdeflate，数值代表吞吐量之比。1.56 倍意味着同一时间多处理约 56% 的数据。

| 作者初测场景 | Rattle 相对 libdeflate 的解压吞吐量 |
| --- | ---: |
| AMD EPYC 9R45，预热进程，42 个留出文件，原始 DEFLATE 流 | 两个优化版同为 1880 MiB/s，对方 1179 MiB/s，约 1.59 倍 |
| 同款 AMD，预热进程，完整 zlib 格式，整文件，汇编版 | 1.56 倍 |
| 同款 AMD，新进程，完整 zlib 格式，整文件，汇编版 | 1.31 倍 |
| 同款 AMD，新进程，完整 zlib 格式，4 KiB 小块，汇编版 | 0.36 倍 |
| Intel Xeon 6975P-C，预热进程，完整 zlib 格式，整文件，汇编版 | 1.45 倍 |

[原始流图](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/examples/zlib/plots/decompression.svg)去掉了 zlib 的头部和校验和处理。[完整格式测试表及方法](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/examples/zlib/benchmark/README.md)另列进程状态、数据大小和芯片。新进程组未把启动进程本身计时。作者披露，最终修改前已测过大部分留出文件，据此调整了输出缓冲区的分配方式。测试也未衡量内存占用。示例缺少流式处理和预设字典等功能。因此，这些数值支持“验证过的实现也能很快”，无法推出“Rattle 比 Rust 快 60%”或“数学证明让程序加速”。

## 五、其他演示和原文说法核对

| 说法 | 核查和建议 |
| --- | --- |
| 可以一直验证到机器码 | 有条件成立。后端从 MIR 出发，结论落在 x86-64 Linux 模型中运行的可执行字节上。源码转 MIR 的前端仍须信任。[作者本人解释了翻译错误的后果](https://news.ycombinator.com/item?id=50956637)。 |
| 通过验证就不会出错 | 范围过大。规则可能漏写，可信组件可能出错，资源耗尽仍能中止执行。跳过证明的构建连内存安全也没有相应保证。还不能据此承诺对所有平台、外部 C 代码、分布式服务都有效。[威胁模型](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/docs/THREAT_MODEL.md) |
| 光追性能媲美工业级引擎 | 作者将程序与调用 Embree 4.4 的 C++ 基线比较。百万图元场景总耗时约为对方的 0.9 至 1.0 倍，小场景为 1.2 至 1.6 倍，大场景单看加速结构构建要 4 至 5 倍。收敛定理指向理想化规范，有限采样仍有误差。作者说明基准未随仓库附上。[光追示例](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/examples/ray_tracer/README.md) |
| 验证了一个小编译器 | 成立。对象是处理 64 位整数算术和位运算的小语言，输出 x86 Linux 可执行文件。比较的是运行时打印的结果与解释器答案。“字节码”容易让人误会还要虚拟机执行。[表达式编译器](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/examples/exprc/README.md) |
| AnTT 验了 23 万多个定理 | 属于移植和复查已有数学成果。按项目统计范围，230,940 条中覆盖了除 88 条外的其余定理，即 230,852 条。不能算成 AI 新发现的定理。[Mathlib 说明](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/antt/mathlib/README.md) |
| 模型能启动 Linux、跑 Doom | 官方展示的是可执行的 Lean 版处理器模型。能跑这些程序说明覆盖面较广，无法证明 Linux、Doom 本身正确，也无法证明模型和真实硬件处处一致。[处理器模型](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/x86-model/README.md)与[演示清单](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/README.md#the-formal-x86-processor-model) |
| Anthropic 用 Scion 全面替换 Git | [官方工程文章](https://www.anthropic.com/research/redesigning-source-control)确认，5 个月迁完的是内部单体仓库。日均合入变更从 5 月约 2500 次增长到 9 月超过 3 万次。不能扩大成全公司所有仓库，也没有证据说明 Rattle 已用于这次迁移。 |

## 六、一分钟为什么只讲这一个例子

照片能让没写过代码的人先理解“测过”和“证明过”的差别。三种实现说明为什么值得费力去证明。最后让同一张照片在传输中损坏，观众就能看出，前面的结论仍成立，但问题已经变了。

**这也是对原文评论区“以后还需要人工审代码吗”的回答。** 在可信前提成立时，人可以少读一部分繁琐证明，把精力留给审查契约、参考实现、运行假设和实际需求。连参考解码器是否符合现实中的格式，团队也仍然要和已有 zlib 实现交叉测试。官方把“怎样让不懂 AnTT 的人读懂契约”列为[开放问题](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/README.md#open-questions)。这件事恰好决定了普通开发者以后能不能真正审得动这些规则。
