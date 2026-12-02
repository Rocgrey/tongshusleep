# Sleep Canopy 0.6.2（36）

本次在原 App 内整理导航和视觉，不变更 Bundle ID、服务地址、HealthKit、蓝牙、本地睡眠模型及主动/自动同步设置。开发基于 `488cfc6776d09ed1bfb3f61565dd57a30df0ea19`（0.6.1），分支 `codex/canopy-integrated-tools`。旧版可从 Git 历史与 `stable/v0.6.1-before-integration` 追溯。

## 页面调整

| 页面 | 当前入口与内容 |
| --- | --- |
| 睡眠 | 认识我的睡眠 → 设备记录 / 系统健康 / 全部记录 → 原有睡眠图表与记录。去掉今晚 15 分钟与第二个自测摘要。 |
| 测睡眠 | 正式 18 项 PSQI、实际历史折线、首次/本次七方面雷达、放松 5 分钟、历史记录。 |
| 助眠工具 | 晚安卡、呼吸、声音陪伴、四类感受的音乐入口。 |
| 科普 | 课程 / 阅读。自测统一进入底部中央“测睡眠”，不再重复设置栏目。 |
| 用户中心 → 设置 → 外观 | 原七套柔和夜色 + 新七套暖色心情；保留日夜、四种质感、开场故事。 |

删除独立“夜间交互体验”与其中的演示题、演示报告、模拟星光和兑换。保留原有开场动画和全局主题，在真实页面使用同一套组件。

## 图表与音乐规则

- 复测图使用本账号同一计分版本、当前记录之前实际完成的问卷；趋势最多八次，雷达虚线为当前保留的首份七项完整有效记录，实线为当前记录。沿用原有最近 24 次本地历史保存上限。
- 首测不生成历史折线或改善结论；七方面缺失不会用 0 补齐。问卷结果不参与睡眠阶段计算。
- “放松 5 分钟”提供现有呼吸工具和按自述困扰筛选的声音入口。呼吸轮次、提示音及语音逻辑保持原有设置，不因进入页面而自动播放。
- 入睡前、夜里醒、醒得早、睡得浅各整理六段声音；24 段声音无重复归组。这是按音色的偏好导航，不是疗效承诺。
- 音乐页可返回全部 24 段或选择音乐/自然音景。切换分类清除前一感受筛选，避免组合出空列表。
- 24 张封面是各自独立的原生静态 Canvas 插画，题材与乐器/音景相对应。无远程下载和逐帧动画，保留原音源、定时渐弱及与录音的互斥规则。
- 分数、推荐依据等长解释放在信息按钮；保留必要来源、日期和科普提示。

## 颜色与可访问性

新暖色：珊瑚晴光、杏子奶糖、金盏暖阳、柿子晚霞、玫瑰心情、蜜桃微风、莓果拥抱。复用 `CanopyTokens`，不另建主题系统。14 套颜色均支持日夜与四种质感，文字及按钮对比度有自动化检查。大字体时声音卡片改为单列，图例自动换行；封面装饰不增加 VoiceOver 噪声，曲目按钮保留名称和播放语义。

## 构建与自测

打开 `sleeptongshu.xcodeproj`，选择 `sleeptongshu` scheme；戒指工程为 `sleeptongshu-Ring.xcodeproj` / `sleeptongshu-Ring`。Xcode 路径按本机配置调整：

```sh
xcodebuild -project sleeptongshu.xcodeproj -scheme sleeptongshu -destination 'platform=iOS Simulator,name=iPhone SE (3rd generation)' CODE_SIGNING_ALLOWED=NO test
xcodebuild -project sleeptongshu-Ring.xcodeproj -scheme sleeptongshu-Ring -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
```

1. 首页确认“认识我的睡眠”下方直接出现三种记录来源，没有 15 分钟或演示入口。
2. 在“测睡眠”完成正式问卷；首测只显示本次七方面图。完成后可进入呼吸与音乐；复测后看到真实日期和对比。
3. 到“助眠工具”，逐一打开四种感受；选择后才播放。全部 24 段各有封面，顶部控制仍可停止和设置定时。
4. 在用户中心外观逐一切换新七色，查看首页、音乐及测睡眠；检查日夜与大字体。
5. 确认原设备检测、系统健康、课程、健康记录、账号及同步入口仍可到达。

模拟器问卷测试需显式同时传入 `-ui-testing` 和 `-ui-testing-psqi-history`，使用隔离目录与明确标注的测试记录；不写入真实历史、不上传测试问卷。本轮不覆盖安装手机，不把模拟器图表宣称为真实 HealthKit 或 BIO 数据。

## 主要文件

| 文件 | 变更 |
| --- | --- |
| `SleepDashboardView.swift`、`CanopySleepHero.swift`、`GroveJourney.swift` | 合并首页入口，整合自测后的放松工具。 |
| `CanopyPrototype.swift` | 删除独立演示及虚拟记录。 |
| `PSQIReportCard.swift`、`PSQIView.swift` | 共享真实复测图、雷达与简短提示。 |
| `PSQI.swift` | 增加仅 Debug + 显式 UI 测试参数启用的隔离问卷样本。正式计分和保存逻辑不变。 |
| `CanopyTheme.swift` | 新七色及暖色外观分区。 |
| `NoiseArtwork.swift`、`SleepSoundSuggestions.swift`、`SleepRelaxation.swift` | 24 封面、四种感受入口与互斥筛选。 |
| `SleepGroveViews.swift`、`SleepClassroomView.swift`、`SleepTongshuApp.swift` | 助眠工具命名，去掉重复自测和演示入口。 |
| `IntegratedSleepTests.swift`、`CanopyTests.swift`、相关 UI 测试 | 历史图、封面、主题、导航、正式问卷及声音库回归。 |
| 普通工程版本设置、`Configuration/VeepooRing.xcconfig` | 同步版本 0.6.2（36）；本机既有签名与能力修改不纳入提交。 |

## 验证结果

- 普通工程模拟器构建及戒指工程 generic iOS 无签名构建通过。
- 单元测试执行 284 项：283 通过、1 跳过、0 失败。跳过项需要显式开启线上写入，本次没有向真实账号上传测试健康数据。
- 测试覆盖 14 色 × 日夜 × 4 质感的文字、按钮对比度，24 封面非空且图像不同，四类声音无重复，以及真实问卷历史筛选和首测无虚构基线。
- 13 项相关 UI 用例最终通过：原功能导航、四段开场、减少动态效果及大字体引导、全部色卡/质感/日夜切换、真实问卷复测图及练习跳转、四类音乐筛选、健康提示、通知直达、商品返回、正式 18 题与 24 声音入口/播放停止、大字体问卷及晚安卡。
- 新封面增高了声音卡片，自动化滚动改为小距离双向拖动，避免越过目标曲目；同时修正用例的曲目 ID 转义和重复点击当前 Tab 自动返回的问题。相关用例均已重新运行通过。
- 修复截图检查发现的小树保留旧配色问题；静态 Canvas 只在主题改变时重绘，雷达也随主题和日夜切换更新。
- 截图与说明：[375 点模拟器截图](screenshots/v062/README.md)。问卷与睡眠数字为明确标注的 UI 测试内容。
- 本轮没有重新进行真实 HealthKit、BIO 蓝牙或锁屏音频联调，没有覆盖安装 iPhone；这些仍需手机确认。
