# BIO 生物阻抗与体成分 · 0.6.5（39）

## 操作

1. 登录当前账号，在「用户中心 → 监测与设备 → 设备检测」连接 BIO-7349，等待原有同步完成。
2. 进入「生物阻抗与体成分」。用户中心和设备页均有入口；不会新增底部 Tab。
3. 没有报告时展示厂家提供的测量姿势图：手环佩戴于左腕，右手手指轻触两侧电极，双手不要相碰，保持安静。以厂家说明的适用条件为准。
4. 点击「开始测量」：先短暂检查电极接触，采集最多约 35 秒，停止后读取体成分历史。倒计时是采集剩余时间，不是报告完成百分比。
5. 也可点击「读取已有报告」，只查询设备保存的结果。开始与读取按钮在设备断开、其他同步运行或未登录时不可用。
6. 报告顶部显示体脂肪率、水分率的实际百分比图环。每项指标独立一行，带图标、单位、同设备历史趋势及「结论与建议」提示。没有返回的指标显示「设备未返回」。
7. 通过顶部历史菜单切换，垃圾桶删除当前账号本机报告。删除不清除手环内记录，再读取可能重新导入。
8. 主动停止、离开页面、进入后台、断连、切换账号时结束采集，尽力发送停止命令。实际测量请保持前台。

## 协议依据

已阅读用户提供的 Android/iOS 260622 Demo：

| 厂家资料 | 核实结果 | App 对应 |
| --- | --- | --- |
| Android 操作指南 `measureBiaDetect` | 类型 `0x400`，数组首项 1/0 表示电极接触 | 1024 传感器启动/停止 |
| Android 操作指南 `measureBia` | 类型 `0x200`，数组末项 1 表示存在结果；需要停止并同步历史 | 512 传感器启动/停止，状态与完整报告分离 |
| `MeasureHealthActivity.kt` | 示例测量约 35 秒 | 有界前台采集，随时停止 |
| `ProtoBufDataParsePersenter.java` | 第三方 V2 历史的 BIAOutput | 线协议历史类型 15，非 SDK 回调事件号 72 |
| iOS `ZRHealthData.h` 的 `ZRBiaDataModel` | 22 个 float 字段和单位 | 已有 `IW_BIAOutput` 全字段映射 |
| 用户 `IMG_2498.PNG` | 左腕佩戴、右手接触两侧电极的示意图 | 仅裁取示意图，移除状态栏、其他界面与文字 |

复用现有 SwiftProtobuf、WearableProbeClient 的 BLE 分帧/CRC/写回确认/超时和范围读取。没有引入另一套蓝牙 SDK 或重写体成分公式。自动设备同步仅对当前已确认的 BIO9 / 103 协议尝试读取 BIA 历史，其他型号不会增加无关查询；专项读取最多 64 条历史目录记录，普通接入同步仍最多 8 条该类型记录。

厂家 proto2 将所有 BIA 浮点字段标记 required，但本功能对类型 15 允许部分字段缺失，再逐项用 `hasX` 检查；其他类型保留完整性检查。明确存在的有限非负值才进入报告，百分比限 0–100；该过滤是格式检查，不是健康参考范围。原始字节保留供核对。

## 指标与解释

包括用户要求的 20 项，以及协议另有的阻抗和蛋白系数，共 22 项：体脂肪率、肌肉量、水分率、内脏脂肪等级、骨量、脂肪质量、水分质量、蛋白质量、基础代谢率、相位角、细胞内液/外液质量、去脂体重、体细胞质量、细胞内/外质量、钠钾比值、BMI、体细胞指数、厂商理想体重估计、阻抗、蛋白系数。

肌肉量和去脂体重按协议显示 kg，未照搬截图中的百分比。报告不把原始信号直接推算成上述结果。没有厂商验证范围时，不编造正常/偏高/偏低区间和疾病结论；每项提示说明含义、当前结果性质、测量一致性建议和已知限制。

- 骨量不是骨密度；钠钾比不是血液钠钾；基础代谢率不是每日饮食目标。
- 理想体重仅保留厂商字段供溯源，不当作个人目标或减重建议。
- 各质量字段存在重叠，不相加，不绘制误导性的总量堆叠图。
- 百分比图环仅表示设备返回比例，不是健康评分。

## 日期、去重与本机保存

当前 BIAOutput 和第三方 V2 包均没有可靠测量日期。保留设备、固件、序号、原始 Protobuf、首次读取和最近读取时间；`measuredAt` 留空。历史菜单与趋势明确使用读取顺序，不虚构每日测量。采集后读到旧报告仍会如实说明，不能宣称一定产生了新测量。

同设备键 + 历史序号 + BIA 内容 SHA-256 作为去重键。重复读取保留首次读取时间，更新最近读取时间；同序号不同内容保留为另一份结果。完全相同的序号和内容因协议没有时间，无法判断是否为另一场相同结果的测量，当前保守合并。最多保留 500 份本机报告，单指标图表最多显示选定报告之前的 12 个有效结果。

本机 JSON 保存在 Application Support/bia-reports，文件名按服务地址和稳定 user ID 哈希隔离，启用文件保护、不进入备份。文件读写在 actor 串行执行，退出即清空页面，旧请求不会写到新账号。删除不会修改睡眠 SwiftData、备注或其他健康记录。

专项测量报告仅在本机保存，没有猜测或新增 Web 上传接口。原有用户开启的设备接入诊断自动同步保持既有行为，接入报告中读取到的类型 15 原始包仍可进入原链路；不宣称后台已经有体成分专页。开场、睡眠、课程、录音、PSQI、HealthKit 及其他同步功能保留。

## 文件

- `sleeptongshu/BIAReport.swift`：22 项指标、存在性/单位、解析、来源、去重、实时状态。
- `sleeptongshu/BIAStore.swift`：账号隔离、异步本机保存、删除。
- `sleeptongshu/BIAView.swift`：测量引导、状态面板、报告/历史、单项趋势和提示；DEBUG 示例仅显式测试参数启用。
- `sleeptongshu/Assets.xcassets/BIAContact.imageset`：用户提供的厂家测量示意。
- `sleeptongshu/WearableProbeClient.swift`、`WearableProbeReport.swift`：测量互斥/停止、BIA V2 查询及结果回调。
- `SleepTongshuApp.swift`、`MonitoringView.swift`、`SleepGroveViews.swift`：生命周期、账号隔离与复用入口。
- `sleeptongshuTests/BIATests.swift`、`sleeptongshuUITests/BIAUITests.swift`：解析、隔离、协议和界面检查。
- 普通工程版本字段、`Configuration/VeepooRing.xcconfig`、README、Finesse 记录及本说明。

## 构建与验证

```sh
export DEVELOPER_DIR=/Users/ts/Downloads/Xcode.app/Contents/Developer
xcodebuild -project sleeptongshu.xcodeproj -scheme sleeptongshu -destination 'platform=iOS Simulator,name=sleeptongshu Compact UI' CODE_SIGNING_ALLOWED=NO -only-testing:sleeptongshuTests -only-testing:sleeptongshuUITests/BIAUITests test
xcodebuild -project sleeptongshu-Ring.xcodeproj -scheme sleeptongshu-Ring -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
```

40 项相关单元测试与 3 项 BIA UI 测试已通过：全字段、部分字段、缺失不为零、异常浮点/百分比、非 BIA/损坏包、旧 JSON、序号重复和改写、设备隔离、按服务和账号隔离、退出清屏、删除、实时结果标记、启动停止类型、断连不假成功、空引导、明确标注的报告示例、历史选择、解释按钮、浅色/深色和无障碍大字体。全量单元测试 309 项：308 通过，1 项线上写入联调按原规则跳过，0 失败；普通工程构建/测试与戒指工程 arm64 构建通过。Xcode 的可选模拟器诊断收集提示找不到默认路径的 simctl，不影响最终 TEST SUCCEEDED；真实线上写入与真机 BIA 不算已验收。

模拟器截图仅使用显式「界面测试示例 · 非真实测量」，不会保存进生产报告或上传。没有使用真实健康数值作截图。

界面截图见 [截图说明](screenshots/v065/README.md)：

<p>
  <img src="screenshots/v065/bia-empty-guide-no-device.png" width="250" alt="未连接设备的厂家测量引导" />
  <img src="screenshots/v065/bia-report-synthetic-dark.png" width="250" alt="体成分比例图，非真实测量" />
  <img src="screenshots/v065/bia-metric-trends-synthetic.png" width="250" alt="单项指标趋势，非真实测量" />
</p>

尚未完成真实 BIO 电极测量的闭环验证。需要 iPhone + BIO-7349 确认接触反馈、35 秒后历史结果、停止指令、后台/断连停止、固件是否需要额外用户资料，以及与厂家 App 同次测量值的一致性；测试成功不能替代这些真机确认。未覆盖安装用户手机，未部署或迁移线上服务。

源码分支 `codex/bio-body-composition`，原版保留标签 `stable/v0.6.4-before-bia`。预存本机签名、描述文件、隐私配置和其他未提交文件保持原样，不纳入本功能提交。
