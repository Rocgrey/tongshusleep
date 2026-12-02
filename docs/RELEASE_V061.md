# Sleep Canopy 0.6.1（35）

## 版本与范围

- 在现有 iOS 项目增量开发，保留 Bundle ID `com.rocgrey.sleeptongshu`，不新建第二个 App，不迁移或清理健康记录。
- 基线：`3e4debcd332af2990669f7afb6061d4023ee28b8`，0.6.0（34）。稳定标记：`stable/v0.6.0-before-sleep-canopy`。
- 开发分支：`codex/sleep-canopy-night`。原有未提交签名、HealthKit 与背景模式修改保留，不混入本次提交。
- 正式的账号、BIO、HealthKit、睡眠图表、PSQI、课程、音源与自动同步逻辑继续使用原来的服务和存储。本次不改 Web 接口或生产服务。

## 设计与入口

完整 Demo 源码提炼与页面映射见 [设计说明](SLEEP_CANOPY_DESIGN.md)。

1. 默认松绿夜间模式。用户中心 → 设置 → 外观可选择日夜、七种色卡、四种质感和开场故事；选择即时应用并保存在本机。
2. 磨砂深色会保持深色底面；切回其他质感后，按用户选择的日夜模式显示。系统“减少透明度”使用实色卡面。
3. 开场故事播放一轮后进入三步引导；后续启动播放所选故事后进入原 App，可随时跳过。通知打开 App 时直接进入原有目标页，不被引导阻挡。
4. 开场声音由用户点击解锁，是原创低音量五声音阶与合成哈欠气流。离开、切到后台或音频中断即停止；不抢占夜间录音及助眠播放器。开场音随原有系统音量控制，不会自动开播。
5. 首页树形插画旁的体验按钮、用户中心“夜间交互体验”、设置外观均可进入八场景体验。
6. 八场景内的四题仅演示作答与分型交互，不是正式 PSQI；体验分、雷达、历史趋势、21 天星光和兑换均有演示说明，不写入健康数据、不上传、不产生真实订单。正式底部“测睡眠”仍使用完整 18 项问卷。

## 代码

| 文件 | 用途 |
| --- | --- |
| `CanopyTheme.swift` | 七套五基色、四质感、WCAG sRGB 亮度与对比度、缓存的语义变量、外观设置 |
| `CanopyBackdrop.swift` | 三层原生径向渐变、图层动画、Material 卡面、原创色块图标 |
| `CanopyOpening.swift` | 四故事关键帧、固定线宽表情、有限开场音频、三步引导 |
| `CanopyPrototype.swift` | 八场景、成长树、折线面积图、双层雷达、独立演示状态 |
| `SleepTongshuApp.swift`、`AppAppearance.swift` | 全局主题、日夜与外观入口，保留原路由和业务对象 |
| `GroveControls.swift`、`GroveVisuals.swift` | 更新原有按钮、卡面与图标；没有另建一套业务组件 |
| `GroveJourney.swift`、`SleepDashboardView.swift`、`SleepGroveViews.swift` | 开场接入、首页与体验入口 |
| 其余页面视图 | 复用同一背景；可见品牌与权限引导改为 Sleep Canopy |
| `Configuration/VeepooRing.xcconfig`、普通工程配置、`AppInfo.plist` | 名称、版本和静态夜间启动底色 |
| `CanopyTests.swift`、`CanopyUITests.swift`、相关原测试 | 色卡、动作、音频、作答、幂等打卡、兑换及原功能验证 |

旧类名、文件名、URL scheme、服务器接口和 Keychain 标识继续保留，保证兼容。既有课程封面、实物图与声音插画不做单色滤镜；历史领域插画中的固定颜色没有逐一重绘。

## 性能与无障碍

- 背景只用三个 Core Animation 图层缓慢移动，不用 SwiftUI 定时器刷新整个页面。离开页面、后台、低电量或减少动态效果时停止移动。
- 开场 Canvas 的 30 Hz 时钟只存在于装饰叶节点；动画有限时长，不关联蓝牙、SwiftData 或健康查询。
- 主题计算结果按 7 × 2 × 4 组合缓存；切换色卡不重建账号、设备客户端或数据库容器。
- 材质有受控底色覆盖；对背景及材质的最暗、最亮边界测试文字对比度。按钮文字还考虑渐变与透明度后的最差边缘。
- 原生按钮使用 44 点最小触达、系统焦点、动态字体及按压反馈。减少动态效果时开场为静态形象并缩短等待，结果页取消位移。
- UI 自动化关闭无限背景漂移以避免 XCTest 等待动画静止；四段有限开场动画仍实际执行，不以静态截图替代动画验证。

## 构建与体验

使用 Xcode 27.2，打开 `sleeptongshu.xcodeproj`，选择 `sleeptongshu` scheme 和 iOS 模拟器运行。真实 BIO 戒指工程仍使用 `sleeptongshu-Ring.xcodeproj` / `sleeptongshu-Ring`，厂商依赖按原有说明准备。签名团队和本地服务配置沿用原工程，不提交凭据。

```sh
xcodebuild -project sleeptongshu.xcodeproj -scheme sleeptongshu \
  -destination 'platform=iOS Simulator,name=sleeptongshu Compact UI' \
  CODE_SIGNING_ALLOWED=NO build

xcodebuild -project sleeptongshu.xcodeproj -scheme sleeptongshu \
  -destination 'platform=iOS Simulator,name=sleeptongshu Compact UI' \
  -parallel-testing-enabled NO -only-testing:sleeptongshuTests \
  -only-testing:sleeptongshuUITests/CanopyUITests test
```

## 验证记录

- 普通工程 iOS 模拟器构建、戒指工程 generic iOS 无签名构建通过。
- 完整单元测试执行 281 项：280 通过、1 跳过、0 失败。跳过项是需要显式开启线上写入的 LiveBackend 测试；没有为了视觉改版向线上账号写入测试健康数据。
- 最终受影响的色彩、温度展示与开场单元测试再次执行 10 项，通过。
- 7 项相关 UI 场景验证通过：原有五 Tab/健康/设备/科普/助眠可达；四段开场自动结束和跳过；七色卡/四质感/日夜切换；四题/报告/打卡/兑换/工具；减少动态效果分支及大字体引导；通知绕过开场；引导完成后正式自测与重启恢复。
- 小屏验证使用 iPhone SE（第三代），375 点宽度。另检查 iPhone 17e 模拟器首页。音频验证有限时长、PCM 可播放格式、低幅值、两种版本差异；听感仍需真机确认。
- 两次 UI 自动化定位修正：滚动使用小距离拖动，防止跳过列表行；点击夜间开关实际滑块并等待值变化，避免误点整行文字。未通过的中间结果没有作为完成凭据。
- 改动不新增依赖；JSON、plist 和 Git whitespace 检查通过。

截图与索引见 [模拟器截图](screenshots/v061/README.md)。所有图表数字来自明确标示的交互演示或模拟器测试内容，不是设备实测睡眠。

真机仍需确认：系统减少动态效果与减少透明度、开场音实际听感、后台恢复、通知冷启动、真实录音和声音陪伴的互斥；本次模拟器通过不等于完成真实蓝牙与 HealthKit 联调。
