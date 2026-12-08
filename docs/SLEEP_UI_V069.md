# 桐深睡眠 0.6.9（43）

沿用现有 App、Bundle ID 和后台。基于 `2ea02e9` 开发，分支 `codex/sleep-ui-v069`；不修改采集协议、账号、同步接口或持久化模型。

## 本次八项改动

| 模块 | 改动与主要文件 |
| --- | --- |
| 睡眠首页 | `SleepDashboardView.swift` 移除首页晚安块，概览前置；`NightlySleepViews.swift` 复用既有示例图。助眠页晚安卡组件保留。 |
| 身体信号 | `BIONightView.swift` 新增真实夜间指标宫格和独立详情 sheet，显示最近值、单位、缩略图；首页补充呼吸率，缺少图表时展示明确标记的心率示例。 |
| 解读 | 概览下方图标按钮打开原有分析说明，手机监测的报告和备注仍保留在 sheet 中。 |
| 睡眠学堂 | `SleepClassroomView.swift`、`HomeContentView.swift` 增大系列标题；`ClassroomContent.swift` 按稳定 ID 覆盖三项标题，`ClassroomCatalog.json` 同步改名。 |
| 助眠与提醒 | `SleepGroveViews.swift` 顺序为呼吸、安睡仪、紧凑晚安卡、音乐、建议；`SleepRelaxation.swift` 三按钮等尺寸，支持 5/15/30/45/60/90 分钟主动定时；`SleepReminders.swift` 使用所选时长安排本地通知。 |
| App 图标 | `scripts/generate-icon.swift` 和 AppIcon.png 改为深底白色月亮、波浪与星芒，1024×1024、不透明；导航图标不变。 |
| 用户中心电量 | `DeviceBatteryView.swift` 复用已有电量视图，监听当前连接通道；未连接时明确显示空态，不将上次缓存当作当前电量。 |
| BIA | `BIAComponents.swift` 复用佩戴插画和三步骤，测量先弹确认 sheet，连接有效才可开始；`BIAView.swift` 移除折线图，保留历史、22 项指标、环图和分段条；`BIAReference.swift` 按有出处的截图状态提供厂家说明。 |

## 数据与说明边界

- 示例只在 `SleepExampleCharts` 的 `@State` 中生成，来源为 `.sample`，带「示例 · 非本人数据」；不插入 SwiftData、不进入健康统计或 PSQI、不上传。有真实但不完整的睡眠记录时，保留真实记录，不伪造缺失分期。
- 夜间指标来自同一条记录的已缓存 `BIONightPresentation`；只展示实际存在的指标，散点不跨缺口连线。缩略图仅抽样显示，详情保留原采样。DEBUG 密集测试夹具覆盖八种指标，与生产记录隔离。
- BIA 保留 SDK 返回的单位与缺失状态。肌肉量、去脂体重返回 kg，不能套用厂家截图的百分比阈值。
- BIA 状态/建议区保留「厂家说明 · 科普参考，非诊断」。截图未给出的区间不补造厂家结论；有出处的定量建议标明为厂家一般说明，不作为个人饮食、运动处方。
- 提醒由用户主动设置，不根据缺少穿戴记录推断清醒；固定请求 ID 替换上次定时提醒。通知携带 `route=goodnight`，沿用既有打开晚安卡路由。设置页可取消。
- 三项已知系列标题映射能覆盖服务器返回的旧标题；其他课程保持后台发布内容。若其他客户端也要相同名称，应在原后台同步更新这三项标题，无需新增服务或修改部署地址。

## 构建与运行

```sh
export DEVELOPER_DIR=/Users/ts/Downloads/Xcode.app/Contents/Developer
xcodebuild build -project sleeptongshu.xcodeproj -scheme sleeptongshu \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
```

真机使用 `sleeptongshu-Ring.xcodeproj` 的 `sleeptongshu-Ring` scheme，按本机有效开发团队签名后运行。同 Bundle ID 原位升级，不卸载旧 App。签名凭据、手机数据备份、测试原始结果均只存 Git 忽略的 `work/`，不提交。

## 验证与截图

普通工程模拟器构建、Ring 工程真机签名构建通过。最终覆盖 55 项单元测试和 17 项界面测试：BIA 单位/范围/账号隔离、示例不入库及不可上传、自动连接回归、动态目录、提醒时长与路由，以及首页、课程、助眠、电量和 BIA 界面。初次全选运行的 55 项单元与 14 项界面通过，另 1 项指标导航脚本因懒加载移除屏外元素而滚错方向失败；修正测试的回找方式后，该项和两项晚安卡导航/大字体测试重跑通过。产品代码无需为此改动。

结果包只留本机：`work/v069-final.xcresult`、`work/v069-navigation-verified.xcresult`；前者包含修正前的脚本失败，后者为三项导航复核全部通过的结果。

截图均来自模拟器；涉及睡眠/BIA 测试内容的画面已明确标为示例，不是真实测量。

- [首页示例](screenshots/v069/home-example.png)
- [助眠工具](screenshots/v069/v069-tools-light.png)
- [晚安卡与 15 分钟选择](screenshots/v069/v069-goodnight-light-15-minutes.png)
- [深色大字体](screenshots/v069/v069-goodnight-dark-large-type.png)
- [课程系列](screenshots/v069/v069-classroom-series-and-lessons.png)
- [用户中心未连接状态](screenshots/v069/v069-center-disconnected.png)
- [BIA 测量前确认](screenshots/v069/v069-bia-measurement-confirmation.png)
- [BIA 测试报告概览](screenshots/v069/bia-report-synthetic-dark.png)
- [BIA 主指标与厂家说明](screenshots/v069/bia-featured-metric.png)
- [BIA 参考条](screenshots/v069/bia-reference-bar.png)
- [BIA 历史报告](screenshots/v069/bia-history-list.png)
- [夜间体征宫格（测试数据）](screenshots/v069/v069-night-metric-grid-test-data.png)
- [血氧详情（测试数据）](screenshots/v069/v069-night-metric-oxygen-test-data.png)
- [呼吸率详情（测试数据）](screenshots/v069/v069-night-metric-respiration-test-data.png)
- [体温详情（测试数据）](screenshots/v069/v069-night-metric-temperature-test-data.png)

真机已原位升级至 0.6.9（43）并正常启动。升级前后按记录 ID 逐条核对，原有 95 条睡眠记录全部保留。普通启动未传入界面测试参数；新接入报告确认自动连接 BIO-7349，读取到实际电量 46%、2799 条历史记录和 136 个原始包。这不代表所有传感器或新 BIA 测量均已成功返回。

真机本地通知到点投递和点击回到晚安卡、正确接触电极后的新 BIA 报告，需要实际操作验证；模拟器界面通过不代表已经完成真实测量。
