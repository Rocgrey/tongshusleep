# 晚上好 0.6.17 (51)

本次仅调整 iOS 名称、睡眠首页评分、晚安提醒和耳机入口。Bundle ID、Keychain 标识、SwiftData 数据模型、账号接口和上传字段不变；开场动画、开场音乐、课程、PSQI、BIO 和 HealthKit 功能保留。

## 一晚参考分

`SleepNightRating` 只在展示时计算：时长分 = min(100, floor(睡眠分钟 / 480 × 100))；总分 = round(时长分 × 0.6 + 记录内睡眠占比 × 0.4)。85 分及以上、70–84 分和低于 70 分是 App 的展示分组，不是经临床验证的睡眠质量标准。

只使用同一条、连续覆盖且含 3–16 小时睡眠的实际记录。缺失区间、仅卧床、短时小睡、手机估算和示例不计算本人评分。系统健康缺少完整卧床范围时，记录内睡眠占比不标作整晚效率。阶段比例、心率、血氧、年龄及同龄排名均不参与评分。

评分独立于原 `SleepRecord.score`，不写入 SwiftData、不上传、不影响 PSQI 或身体年龄。无记录的评分环为固定展示值，明确标注“示例 · 非本人数据”，仍复用 view state 中的示例图，不产生个人健康记录。

## 晚安卡与提醒

定时提醒移至晚安卡顶部。用户主动选择 5/15/30/45/60/90 分钟；同一提醒 ID 替换之前设置。取消操作移除本次待发与已送达通知，同时阻止未完成的保存请求恢复已取消提醒，不改变其他每日通知订阅。重新进入和前台恢复时从系统待发列表读取提醒时间。

未连接设备时出现连接手环提示；连接入口直接打开设备检测页。通知中的连接提示仅代表设置时的状态，不声称后台知道提醒送达时的实时连接状态，更不根据设备缺失推断用户未睡。

## L6 耳机

“用户中心 → 监测与设备 → 连接蓝牙耳机”提供可点击插画、L6 配对步骤、系统音频输出选择器和当前输出设备名称。以 `AVAudioSession.currentRoute` 为准更新显示，进入页面不改动音频 session，也不抢占正在录音或播放的声音。

iOS 普通蓝牙音频耳机的首次扫描和配对由“设置 → 蓝牙”管理。App 通过公开 `AVRoutePickerView` 选择已配对的音频设备，不使用私有 Settings URL，不用 BLE GATT 连接假装完成耳机音频配对。L6 的首次配对、实际音频输出及断开重连仍需实体耳机联调。

## 构建

使用 `/Users/ts/Downloads/Xcode.app`，打开 `sleeptongshu.xcodeproj`，运行 `sleeptongshu` scheme。项目目标 iOS 17，继续沿用既有签名团队及 Bundle ID。验证命令中的路径和设备 ID 按本机实际配置替换。

```sh
DEVELOPER_DIR=/Users/ts/Downloads/Xcode.app/Contents/Developer xcodebuild \
  -project sleeptongshu.xcodeproj -scheme sleeptongshu \
  -destination 'platform=iOS Simulator,name=iPhone 17e' build
```

## 验证与截图

2026-12-22：iPhone 17e 模拟器的 43 项针对性测试通过（40 项单元回归、3 项 UI 流程），覆盖评分缺失值与示例隔离、原有系统健康和设备睡眠记录、提醒时长与取消、连接手环入口和耳机配对引导。真机签名构建通过，0.6.17（51）已覆盖安装并启动于已连接的 iPhone 15；未卸载 App。

以下截图均来自明确的 UI 测试环境，评分及记录是测试素材，非用户健康数据。耳机截图为模拟器无实体 L6 的状态，不代表已实测连接。

- [无数据评分与图表示例](screenshots/v0617/sleep-example-test.png)
- [测试设备记录的评分（深色）](screenshots/v0617/sleep-device-fixture-test.png)
- [置顶提醒与取消反馈](screenshots/v0617/goodnight-cancelled-test.png)
- [耳机页面](screenshots/v0617/headphone-simulator-test.png)
- [L6 配对步骤](screenshots/v0617/headphone-guide-test.png)
