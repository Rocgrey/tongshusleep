# Sleep Canopy 0.6.6（40）· 睡眠示例与体成分范围图

## 本次变化

- 「睡眠 → 设备记录 / 系统健康 / 全部记录」共用来源范围内的真实记录判断。没有真实记录时显示「示例图 · 非本人数据」：阶段时间轴、阶段占比、7/30 天时长趋势和模拟心率。图表详情也标示例。
- 一旦当前分区有可见的真实记录，自动展示真实内容。另一来源的记录不会伪装成本来源的记录。例如有 BIO 记录而无 HealthKit 记录，设备/全部展示 BIO，系统健康仍展示示例。
- 仅卧床、未分期睡眠或 BIO 夜间观测也属于真实记录，保留实际内容，不用示例阶段填补。归档的 HealthKit 记录不算当前有效记录。
- 系统健康无记录时保留统一读取按钮、实际读取状态和排查说明；示例不意味着读取成功。仍不根据空查询断言用户拒绝授权。蓝牙连接不等于配套 App 已写入系统健康。
- 示例只在视图内存中创建，不插入 SwiftData，不进入统计、身体年龄、睡前建议或上传。没有改动真实睡眠导入、去重、归日或删除策略。
- 「助眠工具」保留 4-7-8 呼吸并前置：4 秒吸气、7 秒屏息、8 秒呼气，每轮 19 秒。现有轻声语音、提示音、轮数、暂停/结束不变，其他工具保留。
- 体成分每项独立一行。具备同单位截图依据的项目增加分段色条、当前位置、数值分界、结论、建议，之后保留同设备历史趋势；参考内的结论和建议均为「请继续保持」。

## 厂家范围依据与边界

已核对用户提供的 260622 Android/iOS Demo、`JAVA示例代码对接文档.pdf`、`4G数据说明最新.pdf` 和 IMG_2485–2498。Demo 和 PDF 提供协议字段或云端对接说明，未提供按年龄、性别、固件、算法版本划分的体成分标准。以下仅是 **厂家 App 截图的范围对照**，不是经过验证的个人身体状态标准。界面明确显示「厂商截图参考 · 适用人群未提供」。

| 指标 | 单位 | 截图分界 | 来源 |
| --- | --- | --- | --- |
| 体脂肪率 | % | 10 / 20 | IMG_2485 |
| 身体水分率 | % | 55 / 60 | IMG_2487 |
| 内脏脂肪等级 | 厂商等级 | 10 / 14 | IMG_2488 |
| 骨量 | kg | 3 / 4 | IMG_2489 |
| 基础代谢率 | kcal/天 | 1500 / 1800 | IMG_2490 |
| 相位角 | ° | 5.7 / 7 | IMG_2491 |
| 钠钾比值 | 厂商比值 | 1 / 2 | IMG_2493 |
| BMI | kg/m² | 18.5 / 24 / 28 | IMG_2494 |
| 体细胞指数 | kg/m² | 11 / 15 | IMG_2495 |

通常为偏低 / 参考内 / 偏高；内脏脂肪第一段即参考内，之后偏高、更高；BMI 为四段。比较与指针使用页面显示的两位小数（原始数据不变），避免协议 Float 的 5.7 解为 5.6999998 后误判。分界值归入右侧区间，区间包含下界、不包含上界。类别条等宽，类别内按数值线性定位，超出显示端点的值钉在边缘，实际数值不截断。零值只有协议明确返回且格式有效时才展示；无值、负值、无穷、NaN 不判定。

范围内的「请继续保持」只指对照该示例范围，不能推断所有身体指标正常；保持的是规律生活与记录习惯，不要求维持当前体重或体脂数值。偏离时给出复测、电极接触、核对个人资料、同条件比较等建议，不照搬截图中未经验证的疾病推断、减脂目标或饮食限制。骨量不等于骨密度、钠钾比不等于血液浓度、基础代谢率不等于饮食目标。

**肌肉量、去脂体重：截图标 %，SDK 标 kg，不能直接比较。** 不擅自改单位，不套用 30/40、70/85 的百分比分界。这两项和其他未提供范围的项目显示真实数值、同设备趋势和说明，不编造范围。设备报告缺失项仍为空，不补算。

本版补充 0.6.5 的「无验证范围不分级」说明：现在提供的是可溯源的截图示例对照，不是新增验证过的标准或体成分算法。测量、停止、历史读取、账号隔离、本机保存与上传边界沿用 [0.6.5 协议说明](BIO_BIA_V065.md)。

## 修改文件

- `sleeptongshu/NightlySleepPolicy.swift`、`NightlySleepViews.swift`、`SleepDashboardView.swift`、`SleepCharts.swift`：三来源示例规则、标记、读取状态和详情。
- `sleeptongshu/SleepGroveViews.swift`：呼吸入口前置。
- `sleeptongshu/BIAReference.swift`：截图分界、边界规则、位置、结果与建议。
- `sleeptongshu/BIAView.swift`、`BIAReport.swift`：范围条、来源说明、结果提示及解释。
- `sleeptongshuTests/BIAReferenceTests.swift`、`NightlySleepTests.swift`：单位、范围、边界、缺失、来源隔离与示例不持久化/不上传。
- `sleeptongshuUITests/BIAUITests.swift`、`NightlyExperienceUITests.swift`、`SystemSleepUITests.swift`：界面检查。
- 普通工程版本字段、`Configuration/VeepooRing.xcconfig`、README、`.finesse/log.json`、本说明与截图。

## 验证

全量单元测试 313 项：312 通过，1 项按原规则跳过，0 失败。范围对照的 4 项单元测试在补充 Float 边界用例后再次通过。

11 项相关 UI 场景完成验证：三来源示例、真实设备记录替换及来源隔离、4-7-8 入口与控制、睡眠大字体、空结果读取、仅卧床、未分期、BIA 空引导、合成报告/历史/单位解释、浅色无障碍大字体、范围内外结论/建议。最初范围图的自动化定位失败，发现父卡片标识会覆盖子项；已补上无障碍容器分组，并在最终 6 项复跑中全部通过。系统健康的示例阶段图已移到长说明前。

普通工程的模拟器构建/单元/UI 测试通过，戒指工程 arm64 iOS 构建通过。截图均为标注的测试内容，见 [截图与场景](screenshots/v066/README.md)。构建仍有原有厂商静态库空符号、AppIntents 元数据和 iPad 方向提示；没有新增编译错误。Xcode 可选模拟器诊断收集的默认 simctl 路径提示不影响最终 TEST SUCCEEDED。

```sh
export DEVELOPER_DIR=/Users/ts/Downloads/Xcode.app/Contents/Developer
xcodebuild test -project sleeptongshu.xcodeproj -scheme sleeptongshu -destination 'platform=iOS Simulator,name=sleeptongshu Compact UI' CODE_SIGNING_ALLOWED=NO -only-testing:sleeptongshuTests
xcodebuild test -project sleeptongshu.xcodeproj -scheme sleeptongshu -destination 'platform=iOS Simulator,name=sleeptongshu Compact UI' CODE_SIGNING_ALLOWED=NO -only-testing:sleeptongshuUITests/BIAUITests -only-testing:sleeptongshuUITests/NightlyExperienceUITests -only-testing:sleeptongshuUITests/SystemSleepUITests
xcodebuild build -project sleeptongshu-Ring.xcodeproj -scheme sleeptongshu-Ring -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO
```

## 真机操作

1. 未有睡眠记录时，依次切换三个来源，检查示例标记；示例不会出现在本地健康记录和上传队列。
2. 实际连接 BIO 并读取：设备和全部记录应切换到设备实际记录；系统健康只受实际 HealthKit 导入影响。
3. 在系统健康点击「从系统健康读取」，允许所需读取项目。已有真实记录显示真实图；无记录保留实际提示和标记示例。仅卧床/未分期不显示推算分期。
4. 「助眠工具 → 4-7-8 呼吸」开启轻声语音/提示音，确认 4/7/8 秒同步和暂停/结束；不适时停止。
5. BIO 同步完成后进入「生物阻抗与体成分」，按照姿势图轻触电极，主动测量或读取已有报告。比较同次厂商 App 返回值；参考条只对照截图，单位不一致项不判高低。

模拟器截图均为明确标注的测试内容，不代表真实读取或测量。本轮尚未验证真实 BIO 电极测量、用户 iPhone 的新记录替换和实际声音输出；没有覆盖安装用户手机，没有更改 Web 或部署线上服务。

代码继续在 `codex/bio-body-composition`；旧版提交保留，预存的签名、HealthKit/隐私配置及无关未提交文件不纳入本次提交。
