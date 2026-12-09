# 桐深睡眠 0.6.11（45）

基于 `a4125b2`，分支 `codex/bia-profile-yawn-v0611`。本轮仅调整开场音、外观音色设置和 BIA 资料及参考展示，保留其他功能、测量姿势确认和现有设备采集流程。

## 开场声音

- 修复 `play(story:)` 忽略剧情的问题。只有「哈欠传染」叠加哈欠，其余故事只播放原有五声音阶背景音乐。
- 设置 → 外观 → 开场小故事 → 哈欠声音：儿童 / 女生 / 男生，默认女生；支持试听及停止，偏好持久化。
- 本地没有可用的真实哈欠录音。本版使用周期声门源、三路共振峰滤波、自然起落包络及不同基频（250 / 200 / 120 Hz）合成人声音色，明确标注「合成人声音色」。不再把随机噪声作为哈欠，不声称真人录音。
- 保留开场音总开关、录音及白噪音互斥、快速切换任务隔离、后台与音频中断停止。试听为用户主动播放，不修改总开关。

## BIA 资料与报告

用户中心及监测与设备入口共用 `BIAEntryView`，进入报告前确认真实身高、体重、性别和年龄。首次缺项为空，保存按钮不可用；可带入当前账号已填资料或实际获准读取的系统健康资料。报告顶部可重新填写。

资料采用本地轻量 Codable 模型，按既有服务地址和稳定账号 ID 隔离，受文件保护并排除系统备份；登出或切换账号立即清空当前展示。当前服务未发现资料同步 API，因此**仅保存于当前账号的本机空间，不承诺云端或跨手机同步**。没有把健康资料存入全局 AppStorage。

本地 BMI = kg / (cm/100)²，仅作一位小数对照，不覆盖设备返回的 BMI，也不根据身高体重补算体脂率。资料未写入设备；设备算法使用了什么输入仍不可从现协议确认。

首次导入新报告时附上用户资料快照，字段名 `readingProfile`。它是「首次读取资料」，不是设备确认的测量输入；协议仍未提供测量时间。重读同一报告保留原快照，旧报告缺少快照继续为空，不追补当前资料。新增可选字段兼容旧报告。

## 参数表和展示

已逐张核对 IMG_2485–IMG_2498，以及 `BIA参数说明.xlsx` 的 Sheet1。源文件 SHA-256：`c366243536369afa258c4116d53ef070549e9754d7bcf63fd30f8e503861ab1b`。

`scripts/import_bia_reference.py` 使用 Python 标准库读取稀疏单元格，导出 22 项名词解释、原文档位说明及编号建议至 `BIAReferenceCatalog.json`，App 离线读取。正常档的两张卡均为「请继续保持」；缺失的非正常档建议标明「参数表未提供该档建议」，不从其他行补造。

- BMI：偏瘦 / 正常 / 超重 / 肥胖；相位角最高档为「良好」；内脏脂肪为正常 / 偏高 / 超高；其余参考内改为正常。
- 维持男女范围及包含上限规则。内脏脂肪表在10处重叠，按「偏高（包含）」采用10起，15为超高；没有擅改为截图中的14。
- 钠钾比偏低行原文描述均衡，与档位语义错位。按本次要求主卡归位为「可能钾摄入偏高，但无直接健康危害」，详情保留原文和修正说明。此项是一般性源文案说明，不能把设备比值当作钠钾化验。
- 成人参数不套用未满18岁的资料；年龄不参与自造额外阈值。肌肉量及去脂体重仍为kg，与表格百分比不直接比较；无阈值指标保持设备数值、解释和「暂无可比范围」。
- 分段条沿用上方阈值、下方标签和蓝点指针，颜色及状态圆点按橙 / 青绿 / 珊瑚红 / 深红区分；良好为青绿。
- 结果和建议默认两行，可「展开全文」保留完整编号；详情页可看原始说明。保持「厂家说明 · 科普参考，非诊断」角标及非个人处方说明。
- 原有测量示意图、35秒采集确认和取消流程不改；不恢复折线图，不生成或上传示例报告。

## 改动文件

| 文件 | 用途 |
| --- | --- |
| `CanopyOpening.swift`、`CanopyTheme.swift` | 剧情音效、共振峰合成、音色偏好和试听 |
| `BIAProfile.swift`、`BIAProfileView.swift` | 资料校验、BMI对照、双入口前置及编辑 |
| `BIAStore.swift`、`BIAReport.swift` | 账号本机资料、向后兼容报告快照及源解释 |
| `BIAReference.swift`、`BIAReferenceCatalog.swift`、`BIAReferenceCatalog.json` | 档位、原文说明、来源与单位边界 |
| `BIAView.swift`、`BIAComponents.swift` | 资料条、展开全文、状态配色及说明 |
| `SleepGroveViews.swift`、`MonitoringView.swift` | 两个入口复用前置页 |
| `scripts/import_bia_reference.py` | 可复现的Excel标准库提取 |
| 相关单元及界面测试、截图 | 边界、隔离、音色、资料与交互验证 |

版本号更新为0.6.11（45）。开发前已有的签名、权限、scheme修改不纳入本轮提交；普通工程只提交版本号差异。

## 运行

本地工程：`/Users/ts/Documents/Codex/2026-10-23/app-10pro-app-ios-app-app`。

```sh
export DEVELOPER_DIR=/Users/ts/Downloads/Xcode.app/Contents/Developer
xcodebuild build -project sleeptongshu.xcodeproj -scheme sleeptongshu \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
```

真机沿用Ring工程有效签名，本机通过命令行补齐用户正在迁移的健康、麦克风及体动用途说明。未改生产服务或数据库。

## 验证与截图

25项单元测试通过，覆盖真实协议字段、旧报告解码、重复读取、账号资料隔离与持久化、非法输入、设备BMI不被覆盖、全部参考范围、三音色差异、只有哈欠剧情叠加人声及音频任务。

初轮4项界面测试通过，包含资料填写/重填、完整建议、正常双卡、原测量引导、音色选择及重启持久化。最终单元测试再次25项通过，第二入口和正常档界面复测通过。

浅色辅助功能XXXL检查先发现测试脚本两处假设不成立：Form没有创建屏幕外的保存/年龄行；底部提示区随动态字体变高，原脚本按按钮位置判断而误点其背后的说明。改为先滚动创建表单行，并以整个固定底栏边界定位，不改业务逻辑。失败结果保留在本机 `work/v0611-final.xcresult`、`work/v0611-large-verified.xcresult` 和 `work/v0611-accessibility-final.xcresult`，不宣称这些运行全部通过。

修正后浅色XXXL填写资料、进入报告、测量按钮与指标说明页检查通过，最终结果 `work/v0611-large-final-pass.xcresult`。本轮共6项不同的界面测试通过（正常档复测计一次）。系统测试日志仍有SwiftUI Form推入时的临时frame警告，未见布局残留或崩溃；音频会话启停沿用现有同步API，工具提示可迁移异步API，本轮未重构共享音频管理。

0.6.11（45）已在连接的iPhone原位安装并启动，确认进程仍在。升级前后按ID比对97条睡眠记录，缺失0条。手机备份和原始日志仅在Git忽略的 `work/` 内。

新BIA电极实测及三种合成音色的主观听感仍需真机操作，不宣称已取得新的实际体成分测量。

- [测量资料 · 测试输入](screenshots/v0611/bia-profile-test-input.png)
- [哈欠音色设置](screenshots/v0611/yawn-voice-settings.png)
- [编号建议展开 · 测试数据](screenshots/v0611/bia-expanded-advice-test-data.png)
- [正常档双卡 · 测试数据](screenshots/v0611/bia-normal-status-test-data.png)
- [分段条 · 测试数据](screenshots/v0611/bia-range-test-data.png)
- [浅色辅助功能XXXL · 测试数据](screenshots/v0611/bia-light-large-type-test-data.png)
