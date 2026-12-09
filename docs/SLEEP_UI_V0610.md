# 桐深睡眠 0.6.10（44）

基于 `9ce6b7a`，分支 `codex/sleep-ui-v0610`。沿用 App、Bundle ID 和后台，不改账号、设备协议、存储结构或同步接口。

## 五项调整

| 范围 | 改动文件及结果 |
| --- | --- |
| 一晚概览 | `SleepCharts.swift`、`NightlySleepViews.swift`、`SleepDashboardView.swift` 放大阶段轨迹与分期环；各来源无真实记录时继续展示明确标记的示例图。 |
| 身体信号 | `CanopyTheme.swift`、`SleepTongshuApp.swift`、`BIONightView.swift` 使用独立的八色图表令牌。指标图、缩略图、标题颜色对应；心率曲线加粗。适配全部配色、日夜及质感组合。 |
| BIA | `BIAReference.swift`、`BIAReport.swift`、`BIAView.swift`、`BIAComponents.swift` 参考随附参数表更新区间与科普说明。状态与建议仅标注“科普参考 · 非诊断”，不展示“厂家说明”。 |
| 用户中心 | `SleepGroveViews.swift` 为账户和监测与设备入口复用其他卡片的底板、内边距及圆角；日间为白色系，夜间保持统一深色适配。 |
| 开场音 | `CanopyOpening.swift` 默认播放原创合成音乐和哈欠气流音；保留动画、三个选择和跳过。开场页开关与“设置 → 外观 → 开场小故事 → 开场音乐与音效”同步持久化。快速切换不会由旧任务停止新播放；录音或助眠音频工作时不抢占。 |

## 数据边界

- 示例仍仅在 `SleepExampleCharts` 的 view state 中生成，不进入 SwiftData、健康统计、PSQI 或上传。真实但未分期的记录仍展示真实内容，不补造睡眠阶段。
- BIA 保留 22 项原始值和单位；部分参考范围区分男性、女性。默认使用获准读取的系统健康参考资料，也可手动选择；资料缺失时不默认套用男性范围。
- 参数表多数正常区间包含上限，比较按显示精度处理；BMI 按 18.5/24/28 分界。内脏脂肪等级原表在 10 处有重叠，本版按“偏高（包含）”采用 10 起、15 再分段。
- 蛋白质系数补充 2.8–3.8 区间。肌肉量、去脂体重的表格范围是百分比，设备返回 kg，继续不直接套用。
- 说明和建议为审慎改写的科普内容，不根据阻抗估算确认疾病、营养状态或制定饮水、蛋白质、热量处方。没有结果继续留空。

## 验证

普通工程模拟器测试构建和 Ring 工程真机签名构建通过。12 项相关单元测试、8 项不同的界面测试均已通过，覆盖参考组和包含上限、无效值、全部主题对比度、哈欠音频、快速重启播放、开关持久化、三来源空态不入库、八指标详情、真实记录与大字体布局。

首次界面运行有一项测试错误：启动参数固定男性参考组，阻止了测试中的动态选择，且菜单查询存在重名。移除该项测试的固定参数、使用稳定菜单标识后，切换测试通过；不为测试改写实际设备值。

本机结果包：`work/v0610-validation.xcresult`（含修正前的测试脚本失败）和 `work/v0610-final-validation.xcresult`（最终重跑全部通过）。不提交原始结果或手机数据。

0.6.10（44）已在连接的 iPhone 原位安装并启动，随后确认进程仍在。升级前后 97 条睡眠记录按 ID 核对全部保留。备份仅在被 Git 忽略的 `work/v0610-phone-before` 与 `work/v0610-phone-after`，不含完整设备或 Keychain 备份。

哈欠为合成音效；已验证音频生成与播放任务，真机音量和个人听感仍需实际试听。新 BIA 测量仍需正确接触电极后验证，本轮不声称已取得新的实测报告。

## 构建与截图

本地项目：`/Users/ts/Documents/Codex/2026-10-23/app-10pro-app-ios-app-app`。

```sh
export DEVELOPER_DIR=/Users/ts/Downloads/Xcode.app/Contents/Developer
xcodebuild build -project sleeptongshu.xcodeproj -scheme sleeptongshu \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
```

真机沿用 `sleeptongshu-Ring.xcodeproj` / `sleeptongshu-Ring`，使用本机有效签名配置。开始本轮前已有的签名、权限和 scheme 修改保留在工作区，未纳入本次提交；普通工程配置文件仅提交版本号变化。本机 Ring 构建通过命令行补齐当前本地权限说明迁移所需的健康、麦克风和体动用途文字。

下列截图来自模拟器，底部附测试标识；涉及体征的值均为界面夹具，不是真实测量。

- [概览示例图](screenshots/v0610/home-example.png)
- [身体信号宫格 · 测试数据](screenshots/v0610/body-signals-test-data.png)
- [用户中心卡片](screenshots/v0610/center-white-cards.png)
- [BIA 参考区间 · 测试数据](screenshots/v0610/bia-parameter-reference-test-data.png)
- [BIA 女性参考组 · 测试数据](screenshots/v0610/bia-female-reference-test-data.png)
- [开场音设置](screenshots/v0610/opening-audio-settings.png)
