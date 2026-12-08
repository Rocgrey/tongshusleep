# BIA 报告展示调整 · 2026-12-08

## 页面结构

```text
生物阻抗与体成分
├─ 无报告：放大的 BIAContact 插画 → 三个小图标步骤 → 简短提示
└─ 有报告
   ├─ 原有报告 Menu + 删除
   ├─ 双环概览（实际返回的体脂肪率、身体水分率）
   ├─ 历史报告卡片（读取时间、设备名、选中标记 / 箭头）
   │  └─ 更早的报告（超过三份时展开）
   ├─ 原有采集状态 / 读取已有报告 / 姿势入口
   ├─ 重点 / 全部 22 项
   │  ├─ 重点：体脂肪率、肌肉量、身体水分率、内脏脂肪等级
   │  │  └─ 大标题 → 数值与单位 → 原有说明 → 范围条 → 状态块 → 建议块 → 折叠趋势
   │  └─ 全部体成分指标 · 18 项（折叠，其余指标沿用小卡）
   │     或：全部 22 项模式直接列出 22 项小卡
   └─ 原有来源与读取说明
固定底部：测量；采集或读取时原位改为停止
```

重点模式的 4 + 18 与全部模式的 22 是同一份报告的两种展示，不重复生成或保存数据。历史卡点击改变现有 `selectedID`，仍按设备筛选报告趋势。超过三份的历史折叠可展开，不截断报告。沿用原有删除与 Menu。

历史日期继续标「读取于」，不能将其描述为设备没有提供的测量日期；设备名使用记录里的原值。底部按钮复用 `client.startBIA()` / `cancelBIA()`；未连接、账号不可用或同步中保持禁用，未假造可测状态。BIA 详情隐藏本页底部 Tab，使用原生 `safeAreaInset` 预留测量按钮空间，返回后恢复导航。

## 参考图与视觉

已逐张查看 IMG_2485–IMG_2498：2485–2495 为指标、分段条和结论建议，2496–2497 为历史列表及测量入口，2498 为电极接触示意。

- 沿用 `CanopyBackdrop`、`CanopyCardSurface`、`SleepPalette`、系统字体和按压反馈，保留现有日夜主题。
- 双环放大；四个主指标使用基础 28 pt 标题、40 pt 数值。小卡使用 24 pt 数值、14 pt 标题、12 pt 说明；文字随动态字体缩放。
- 状态和建议为独立的浅层 surface，不把它们嵌套进另一张装饰卡。标题 14 pt semibold，正文 14 pt regular，圆点前缀；点击整块可查看原有完整提示。
- 主界面说明最多两行，建议最多三行，完整文本在提示页及辅助阅读标签保留。趋势在大指标里折叠，小卡保留原有图表。
- 阈值移到色条上方，原有标签在下方。指针改为 16 pt 系统蓝圆点与 2 pt 白边；圆点中心按原 `markerFraction` 定位，仅在最外缘留白边空间。条使用 awake / teal / rose，额外高区用 rose 的加深层次。没有更换为纯黑页面或亮蓝主按钮。
- 仍依据原始数据绘制三段或四段，不为了外观把三个区间硬拆成四段。内脏脂肪第一段仍为参考内，不额外生成偏低区间。

## 保留的数据与文案

`BIAReport.swift`、`BIAReference.swift`、`BIAStore.swift` 完全不改动。继续调用原 `conclusion(for:)`、`advice(for:)`、`markerFraction(for:)`，保留字段、单位、分界、舍入、参考来源、存储、去重和隔离逻辑。

「厂商截图参考 · 适用人群未提供」保持可见，合规说明仍在原有 info sheet；不复制截图的健康风险推断、量化饮水或营养摄入建议。主界面保持设备估计、个人记录、科普参考定位。

肌肉量和去脂体重仍为 kg，显示「暂无可比范围 · 查看趋势」，不套用截图百分比阈值。缺失值显示「—」，不补 0；包括缺失的理想体重仍可在全部模式访问。

原有 DEBUG `BIAFixtures` 与 `-ui-testing-bia-report` 不变。截图仅使用此显式测试开关，不是真实测量，也不进入生产数据。

## 文件清单

| 文件 | 调整 |
| --- | --- |
| `sleeptongshu/BIAView.swift` | 四主指标/18 项折叠、22 项切换、双环放大、历史列表、引导、复用小卡及范围条 |
| `sleeptongshu/BIAComponents.swift` | 状态/建议展示块与隔离观察的固定测量按钮 |
| `sleeptongshuUITests/BIAUITests.swift` | 结构、历史切换、缺失项、全部模式、分段图、大字体、底部按钮检查与截图 |
| `README.md`、`.finesse/log.json` | 展示层调整记录 |
| 本说明、`docs/screenshots/bia-layout/` | 参考、验证、操作及截图 |

## 验证与运行

```sh
export DEVELOPER_DIR=/Users/ts/Downloads/Xcode.app/Contents/Developer
xcodebuild test -project sleeptongshu.xcodeproj -scheme sleeptongshu \
  -destination 'platform=iOS Simulator,name=sleeptongshu Compact UI' \
  -only-testing:sleeptongshuTests/BIATests \
  -only-testing:sleeptongshuTests/BIAReferenceTests \
  -only-testing:sleeptongshuUITests/BIAUITests CODE_SIGNING_ALLOWED=NO
```

验证记录：

- `BIATests` 9 项、`BIAReferenceTests` 4 项通过，覆盖字段与单位、缺失值、边界、定位、重复读取及账号隔离。
- Compact UI（375 × 667 pt）6 项界面测试全部通过：空引导与断开设备禁用状态、四主指标/18 项折叠/全部 22 项、历史卡与 Menu 切换、真实数值随选择更新、浅色及辅助功能 XXXL、原有 info sheet 和参考口径。
- 最终代码在 iPhone 17e 模拟器再次通过上述 13 项单元测试及 4 项重点界面测试，包含浅色辅助功能 XXXL，生成下方交付截图。
- UI 定位按实际导航栏和固定底部按钮计算可点击区域，避免将按钮后方的半行误判为可点击；本页仍使用原生滚动与安全区布局。
- 戒指工程通用 iOS 目标构建通过（`CODE_SIGNING_ALLOWED=NO`）；普通工程模拟器构建随测试通过。
- 项目原有签名、权限及工程配置的未提交修改保留，没有纳入本次提交。

真机电极测量不属于本轮已验证内容，未覆盖安装手机或部署 Web。

手动查看：用户中心 → 生物阻抗与体成分。无报告显示引导和固定底部测量；已有报告时选择历史，切换重点/全部。未连接 BIO 时测量按钮不可用，实际采集状态继续由现有 BLE 流程决定。模拟器截图通过显式 UI 测试 fixture 生成，不宣称读取到真实结果。

## 模拟器截图

以下均为 DEBUG 合成报告或无报告状态，不是真实体成分测量。截图由运行中的 SwiftUI 界面自动采集，没有用设计稿代替。

| 交付项 | iPhone 17e |
| --- | --- |
| 四主指标大卡样式 | [体脂肪率](screenshots/bia-layout/bia-featured-metric.png) |
| 上方分界值 / 下方标签 / 蓝色圆点 | [身体水分率分段条](screenshots/bia-layout/bia-reference-bar.png) |
| 历史报告卡片 | [历史列表](screenshots/bia-layout/bia-history-list.png) |
| 固定测量按钮与放大的引导 | [引导与底部测量](screenshots/bia-layout/bia-bottom-measurement-guide.png) |

更多概览、浅色大字体、折叠和缺失值截图见 [截图说明](screenshots/bia-layout/README.md)。
