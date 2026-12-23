# 仿色 FilmGrade（iOS）v1.1

一款本地运行的「AI 视频调色 / 电影仿色」iOS App：选一段视频，套上 17 部经典电影的胶片色调，实时预览、按住对比原片、一键导出发相册；**AI 仿色**——AI 看懂画面自动推荐最合适的影片色调（Apple Vision 场景识别 + Lab 色彩特征匹配），或给它 1 张参考图 / 1 段参考视频一键生成专属 LUT；还可以用 3–12 张剧照生成自己的专属仿色（剧照仿色）。

> 算法来自 skill `movie-color-grade`（Claude 技能 `movie-color-grade-johnsavage.zip`）的完整移植：同一套 Lab 分布迁移数学、同一份 17 个影片 profile JSON（字段完全兼容）。

## 功能

- **AI 仿色（v1.1 新增）**——首页「AI 仿色」卡片 / 调色台顶部「AI 仿色」金色按钮进入：
  - **AI 看懂画面 · 智能推荐**：抽 4 帧 → Apple Vision `VNClassifyImageRequest` 场景识别 → 中文场景标签（夜景 / 城市 / 沙漠 / 雪景…）+ 画面 Lab 色调特征（亮度、反差、色温、色度、绿-品红轴）→ 与 17 部影片档案做 z-score 距离 + 场景先验打分 → 给出 Top 3 推荐（匹配度 % + 理由），点一下即套用到当前视频；
  - **AI 参考仿色**：选 1 张参考图（剧照 / 壁纸 / 调色截图）或 1 段参考视频（自动抽 8 帧）→ 提取明暗曲线、5 色主色板、3 个色相极点 → 33³ LUT，可一键套用到当前视频并保存到「我的风格」；
  - 全部在本机完成（Vision 框架 + Lab 统计），不上传画面。
- **17 部内置影片色调**：Amélie、Barbie、The Batman、Blade Runner 2049、The Grand Budapest Hotel、Drive、Dune、Her、Interstellar、John Wick、Joker、La La Land、Mad Max: Fury Road、The Matrix、Moonlight、The Revenant、Se7en
- **视频分析**：取 8 个等距帧 → CIE Lab 亮度百分位曲线 + 12 个亮度区间的色度均值/方差
- **调色**：Lab 亮度曲线迁移（wL）、去本片色偏 + 加影片色偏（castg）、饱和度增益（satg）、色相「漏斗」向影片主色极点收敛（funnel）、对比度/提黑（dark/lift）→ 生成 33³ 3D LUT → Core Image `CIColorCubeWithColorSpace` 逐帧渲染
- **实时预览**：`AVPlayerItem.videoComposition` 直接挂在播放器上；切换影片 / 拖强度滑条 160ms 防抖重算 LUT
- **按住看原片**：长按瞬间卸载滤镜，松开恢复
- **导出**：`AVAssetExportSession`（H.264 MP4，原声保留）→ 自动存相册 + 分享/存到「文件」
- **剧照仿色**：3–12 张剧照 → Lab 统计 + RGB k-means 5 色主色板 + Lab a/b k-means 3 个主色极点 → 存为 JSON profile，可反复使用
- **可调参数**：调色强度 0–100%，胶片颗粒 0–10
- 全本地运算、无需联网；iOS 16.0+，iPhone 竖屏

## 目录结构

```
FilmGrade-iOS/
├── FilmGrade.xcodeproj/project.pbxproj   # 手写生成的 Xcode 工程（objectVersion 56）
├── FilmGrade/
│   ├── FilmGradeApp.swift                # @main
│   ├── EmbeddedProfiles.swift            # 17 个影片 profile（从 skill 的 profiles/*.json 内嵌）
│   ├── Info.plist
│   ├── Assets.xcassets/                  # AppIcon（1024 生成图）+ AccentColor
│   ├── Models/
│   │   ├── FilmProfile.swift             # profile 模型（与 skill 的 JSON 字段一一对应）
│   │   └── MovieFile.swift               # PhotosPicker 视频 Transferable
│   ├── Store/ProfileStore.swift          # 内置 + 用户自建风格存储
│   ├── Engine/
│   │   ├── ColorMath.swift               # sRGB ⇄ Lab（与 OpenCV RGB2Lab 同常数）
│   │   ├── StatsBuilder.swift            # stats()：Lq 百分位 + 12 bin 色度统计（移植）
│   │   ├── LookTransform.swift           # transfer_fn() 逐行移植
│   │   ├── LUTBuilder.swift              # 33³ cube，RGBA float32，R 最快变化
│   │   ├── KMeans.swift                  # k-means++ / Lloyd（确定性种子）
│   │   ├── PixelSampler.swift            # CGImage → RGBA8、裁黑边、Lab/RGB 采样
│   │   ├── ClipAnalyzer.swift            # AVAssetImageGenerator 8 帧分析
│   │   ├── ProfileBuilder.swift          # 剧照 → profile（移植 cmd_profile；支持 minCount 单图建风格）
│   │   ├── AILookAdvisor.swift           # AI 仿色：Vision 场景识别 + 色调特征匹配推荐
│   │   ├── VideoGrader.swift             # AVVideoComposition 滤镜链 + 导出
│   │   ├── PhotoSaver.swift              # 写相册（PHPhotoLibrary）
│   │   └── GradeError.swift
│   └── Views/
│       ├── HomeView.swift                # 首页：选视频、17 影片卡、我的风格
│       ├── EditorView.swift              # 调色台：预览、影片条、滑条、导出
│       ├── CustomLookView.swift          # 剧照仿色（选 3–12 张图 + 起名）
│       ├── AIGradeView.swift             # AI 仿色页（智能推荐 + 参考图/参考视频仿色）
│       ├── FilmCard.swift                # 影片卡 / 色板 / 影片详情 sheet
│       ├── PlayerLayerView.swift         # AVPlayerLayer 的 UIViewRepresentable
│       └── Components.swift              # 主题色、Color(hex:)、影片文案
├── .github/workflows/build-ipa.yml       # 云端 macOS 构建未签名 IPA
├── 安装与签名教程.md                       # 零代码分步教程（个人签名两条路线）
└── README.md
```

## 算法对应关系（与 skill 的 grade.py）

| grade.py | App 内 |
| --- | --- |
| `clip_frames()` | `ClipAnalyzer.analyze()`：8 帧，`t = dur*(k+.5)/8`，缩到宽 480 |
| `to_lab()` / `from_lab()` | `ColorMath.srgbToLab` / `labToSrgb`（D65 常数与 OpenCV 一致） |
| `stats()` | `StatsBuilder.stats()`（101 个 L 百分位 + 12 bin 的 ma/mb/sd，≤200 像素的 bin 线性插值补齐） |
| `transfer_fn()` | `LookTransform.apply()`（wL/funnel/castg/satg/beta/lift/dark/strength 全部支持，参数由 profile 的 `params` 字符串解析，缺省 `funnel=0.7`） |
| `write_cube()` | `LUTBuilder.cubeData()`：`N=33`，`b→g→r` 顺序展平（R 最快）→ CIColorCube 数据布局 |
| `cmd_profile()` | `ProfileBuilder.build()`：crop bars → Lab 统计 → RGB k-means(5) 主色板 → 饱和像素 a/b k-means(3) 极点 |
| ffmpeg `lut3d` + noise | `VideoGrader.makeComposition`：`CIColorCubeWithColorSpace(sRGB)` + 低透明度随机噪声颗粒 |

## 校验（Linux 上完成的离线验证）

- 纯算法文件（8 个，Foundation-only）用 Swift 5.10.1 编译器 **完整编译通过**；全部 24 个 Swift 文件 `swiftc -parse` 通过。
- `StatsBuilder` vs grade.py `stats()`（3 万随机 Lab 样本）：Lq/ma/mb/sd 最大绝对误差 **≤ 2.2e-14**。
- `LUTBuilder` vs grade.py `transfer_fn()+write_cube()`（Joker/Matrix/BR2049/Barbie，strength 1.0 与 0.6）：平均绝对误差 **≈1.8e-5**，99.9% 节点 **≤0.0012**；35937 个节点里仅 3 个差异 >0.01（主色极点归属的边界平局抖动，参考实现本身也有该分段不连续性）。
- `KMeans` 在 3 个已知簇（各 3000 点）上精确恢复中心。
- `EmbeddedProfiles` 正确解码 17 个 profile。

> 说明：SwiftUI / AVFoundation / CoreImage 代码无法在 Linux 上类型检查（无 iOS SDK），只做了语法解析与人工审查。首次在 Xcode 里打开若有个别编译报错，把报错信息发来即可修。

## 构建方式

- **Xcode（推荐）**：打开 `FilmGrade.xcodeproj` → Signing & Capabilities 选个人 Team → 选 iPhone → Run。
- **命令行**：
  ```bash
  xcodebuild -project FilmGrade.xcodeproj -target FilmGrade -configuration Release \
    -sdk iphoneos CODE_SIGNING_ALLOWED=NO CONFIGURATION_BUILD_DIR="$PWD/build_out" build
  ```
- **云端**：把工程推到 GitHub，Actions 运行 `Build unsigned IPA`，下载 Artifacts 里的未签名 `.ipa`，再用自签工具个人签名。

## 免责

色调是对电影剧照色彩统计的近似匹配，不是官方 LUT；影片名称归版权方所有；profile 仅含数字统计，不含任何电影画面。仅支持 SDR 视频，HDR 视频请先转 SDR。