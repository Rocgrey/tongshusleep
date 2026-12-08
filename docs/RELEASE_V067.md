# 桐深睡眠 0.6.7（41）

## 范围与版本保护

本轮从 `fd04e6f`（BIA 报告展示调整）继续开发，分支为 `codex/sleep-home-cards`。这是原来的 iOS App：Bundle ID、Keychain、SwiftData 模型、本机记录和后台服务地址不变。显示名称统一为「桐深睡眠」，包括桌面名称、开场品牌、登录、设置、锁屏音乐标题及权限排查说明；保留原开场动画和三个目的选择。

原有签名、entitlements、工程重排与健康 Scheme 的未提交修改保留，不随本轮提交。普通工程的提交仅包含显示名称、蓝牙说明中的品牌及版本号；戒指工程的名称和版本在既有 xcconfig 更新。

## 五块首页

```text
晚安：桐深睡眠 → 120pt 成长树与自测入口 → 晚安卡 / 监测状态
来源与日期：来源菜单 + 上一晚 / 日期 / 下一晚（大字体时纵向排布）
一晚概览：真实轨迹 → 唯一大数字的总时长 / 目标环 → 入睡、结束、效率 → 分期环与四格
身体信号：真实心率曲线或 BIO 原有散点图 → 平均心率 / 血氧 / 夜醒 → 更多体征折叠
趋势：7 / 30 天 → 同一来源的真实时长图；周期内无时长则为明确标记的示例趋势
入口：设备监测 / 睡眠趋势 / 系统健康 / 睡眠学堂，四字标题与色块图标
      保留真实每日阅读及推荐课程
解读 / 活动 / 同步状态：默认收起
```

无真实记录时，概览、信号和趋势三个位置由同一 `SleepExampleCharts` 组件绘制示例；不是新增另一套首页或数据服务。添加记录保留标题栏加号，并在示例组下提供小按钮。常规尺寸来源与日期在一行，大字体时允许分行，点击区域至少 44pt。

四主睡眠阶段继续使用真实分钟数，缺失阶段显示「—」，不按比例生成。清醒记录覆盖不足时次数和效率留空。原来概览的参考分不再占据首页，模型计算和历史记录不变。阶段一般参考与限制仍由 `SleepMetricGuide` → `MetricHelpSheet` 查看；解读使用树插画、一行结论和提示页，备注全文也保留在提示页。

BIO 稀疏体征复用 `BIONightView` 的原始散点，不用连续曲线连接缺口。更多指标、体温及分析进度继续在「更多体征」中查看；均值仍来自缓存的 `BIONightPresentation`，已确认分期时取睡着区间，观测记录则为观测采样均值，不冒称整夜睡眠连续监测。普通心率样本仍使用 `HeartRateChart`。

## 示例隔离

- 来源是否为空继续由 `NightlySleepPolicy.showsExample` 判断；仅卧床、未分期睡眠和只有夜间观测也都是真实记录，不能被整晚示例替换。
- 归档的系统记录不作为可展示记录。各来源独立判断，设备有记录不阻止空的系统健康页面展示示例。
- `SampleSleepRecords.makeMonth()` 仅在 `SleepExampleCharts` 的 `.task` 里生成并持有于 `@State`；不调用 `context.insert`，不传入 `HealthOverviewStore`、PSQI、身体年龄或上传。
- 每个示例图块带「示例图 · 非本人数据」「心率示例 · 非本人数据」或「示例 · 非本人数据」。阶段详情现有示例标记不变。
- 真实记录存在但所选周期没有时长，仅趋势位置显示带标记的示例；真实概览与体征保持不变。示例目标虚线为样式演示，不代表本人目标完成。
- 健康页无可展示项目时复用只读示例卡，关闭其读取按钮，保留健康页唯一的主动读取入口。读取状态仍在原来的状态区域展示，不把空结果解释为拒绝权限。
- 提醒和建议仍只参考真实记录与有效自测；本次只把建议标题压缩为 8–12 字，理由与依据没有改写成新的睡眠判断。

## 文件与复用

| 文件 | 改动 |
| --- | --- |
| `sleeptongshu/SleepDashboardView.swift` | 五块布局、紧凑来源日期、详情折叠及短文本 |
| `sleeptongshu/SleepDashboardCards.swift` | 复用 `CanopyCardSurface` 的展示容器 |
| `sleeptongshu/NightlySleepViews.swift` | 晚安卡嵌入模式、三块示例与独立趋势示例 |
| `sleeptongshu/NightlySleepPolicy.swift` | 仅压缩建议标题，保留筛选与依据 |
| `sleeptongshu/CanopySleepHero.swift` | 120pt 原有树插画，不增加动画计时器 |
| `sleeptongshu/SleepCharts.swift` | 分期环可隐藏重复图例；其他图表及详情保留 |
| `sleeptongshu/BIONightView.swift` | 可复用紧凑散点区域，原完整体征仍可展开 |
| `sleeptongshu/GroveJourney.swift`、`SleepGroveViews.swift` | 色块图标、四个入口及品牌 |
| `sleeptongshu/HealthOverviewView.swift` | 空健康记录复用只读示例，来源检查复用既有策略 |
| `Configuration/AppInfo.plist`、普通工程 pbxproj、`Configuration/VeepooRing.xcconfig` | 名称及版本，不改 Bundle ID |
| `AccountView.swift`、`CanopyOpening.swift`、`CanopyTheme.swift`、`SleepPlan.swift`、`SleepRelaxation.swift`、`PhoneSleepMonitor.swift`、`HealthSourceSelectionView.swift`、`SystemSleepImportView.swift` | 将可见旧品牌改为桐深睡眠 |
| `sleeptongshuTests/NightlySleepTests.swift` | 简短标题及原有隔离回归 |
| `sleeptongshuUITests/SleepHomeCardsUITests.swift` | 三来源、真实替换、缺失状态、大字体、健康空态与本机记录数验证 |
| `sleeptongshuUITests/GroveNavigation.swift` 及相关既有界面测试 | 来源改为原生菜单后的定位、折叠入口及品牌断言 |
| `README.md`、`.finesse/log.json`、本说明及截图 | 使用与验证记录 |

复用 `StageTimeline`、`SleepStageBalance`、`SleepTrendChart`、`HeartRateChart`、`CanopyTreeArt`、`CanopyBlockIcon`、`SleepHomeFocus`、`TonightSleepCard`、`SleepScheduleArt` 与 `MetricHelpSheet`。没有重写采集、鉴权、同步、BIA 或睡眠算法，没有新增 ISI / AIS 字段。

## 构建与验证

```sh
export DEVELOPER_DIR=/Users/ts/Downloads/Xcode.app/Contents/Developer
xcodebuild test -project sleeptongshu.xcodeproj -scheme sleeptongshu \
  -destination 'platform=iOS Simulator,name=sleeptongshu Compact UI' \
  -only-testing:sleeptongshuTests/NightlySleepTests \
  -only-testing:sleeptongshuTests/SleepV2Tests \
  -only-testing:sleeptongshuTests/SystemSleepTests \
  -only-testing:sleeptongshuTests/SleepUploadTests \
  -only-testing:sleeptongshuUITests/SleepHomeCardsUITests CODE_SIGNING_ALLOWED=NO
xcodebuild build -project sleeptongshu-Ring.xcodeproj -scheme sleeptongshu-Ring \
  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO
```

35 项相关单元测试、11 项相关界面用例最终分别通过（分批运行，非全量测试套件）。普通工程模拟器和戒指工程 iOS 无签名构建通过；两个构建产物的显示名均为「桐深睡眠」，版本为 0.6.7（41）。

| 验证 | 结果 |
| --- | --- |
| `NightlySleepTests` / `SleepV2Tests` / `SystemSleepTests` / `SleepUploadTests` | 35 项通过，含来源隔离、跨日归属、去重对账及上传回归 |
| `SleepHomeCardsUITests` | 4 项通过：三来源示例、本机记录数仍为 0、真实记录展示分支、大字体与健康空态 |
| `SystemSleepUITests` 相关 4 项 | 空结果提示、仅卧床、未分期、读取后首页更新及重复读取不新增记录通过 |
| `DeviceDashboardUITests` | 2 项通过：设备步数及体征入口保留、手动来源选择在健康读取后保持 |
| `GroveJourneyUITests/testOpeningPurposeAndCentralAssessment` | 通过，保留开场及三个目的选择 |

相关本地结果为 `work/sleep-home-unit.xcresult`、`work/sleep-home-final.xcresult`、`work/sleep-home-integration.xcresult` 和 `work/sleep-home-source-choice.xcresult`。界面分批执行期间曾因旧控件定位失败；修正折叠区与菜单定位后，对应失败用例均重新通过，不把失败的批次整体记为通过。

### 截图

均为 375 × 667pt 模拟器与明确标记的测试输入，不是本人健康数据。见 [截图目录与说明](screenshots/v067/README.md)。

- [浅色首页](screenshots/v067/home-light.png)
- [系统健康无记录的示例图](screenshots/v067/health-source-example.png)
- [设备概览展示分支（DEBUG 输入）](screenshots/v067/device-overview-fixture.png)
- [设备体征展示分支（DEBUG 输入）](screenshots/v067/device-signals-fixture.png)
- [趋势展示分支（DEBUG 输入）](screenshots/v067/device-trend-fixture.png)
- [解读提示页](screenshots/v067/interpretation-sheet.png)
- [深色大字体](screenshots/v067/large-type.png)

### 真机复核

使用既有签名运行普通或戒指 Scheme，确认桌面与开场名称；在睡眠页逐个切换三个来源，没有该来源真实记录时应出现示例标记。连接 BIO 同步后切回设备记录，已有真实记录应替换对应概览、体征和趋势。系统健康通过主动读取更新后切到系统健康，核对日期、来源与实际记录；仅卧床或没有分期时不能出现补造分期。展开同步状态检查最近读取与同步结果。观察前后本机真实记录数量，不应因浏览示例而增加。

真机 HealthKit 读取、蓝牙采集和 APNs 不属于本次模拟器检查，不把界面测试输入当作真实手环记录。本轮未安装覆盖手机或部署 Web；后端契约不变。
