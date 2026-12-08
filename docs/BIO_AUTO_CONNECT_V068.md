# 桐深睡眠 0.6.8（42）：BIO-7349 自动连接

## 行为

这是现有 App 的蓝牙连接改进，沿用 `RingScanner`、`WearableProbeClient`、电量读取、原始包、历史记录和原有账号同步链路。Bundle ID、本机睡眠记录和接口契约不变。基于 `0b259d9`，分支 `codex/bio-auto-connect`。

- 进入已登录的 App 主界面后，在前台且蓝牙已授权时启动自动连接。原先保存过的 BIO-7349 按 CoreBluetooth UUID 找回，无需再次选择设备。
- 没有保存过 BIO 时，扫描发现名称为 `BIO-7349`（兼容大小写、空格及无连字符写法）即连接。不会把其他 BIO 型号或名称包含额外后缀的设备当作目标。
- 保存过多台同名 BIO 时优先最近连接的一台，不因另一台信号更强就更换。广告没有名称时仍可按已保存 UUID 识别。换设备或系统标识改变后，可手动搜索并选择新设备。
- 连接成功即保存 BIO 的标识，随后继续原有服务发现、通知订阅及数据读取。成功连接不等于已经取得睡眠或体征，仍以原读取状态和实际结果为准。
- 没找到时每轮扫描 12 秒，休息 48 秒后再查找。自动扫描不接收重复广播，也不将无关设备广播发布到界面；主动搜索仍显示原有附近设备列表。
- 连接失败、连接超时或意外断开后，按 5 / 15 / 60 / 300 秒的间隔退避，最高保持 300 秒；成功连接重置失败计数。已有连接、正在连接或正在交接专用设备会话时不抢占。
- 蓝牙关闭后清理旧连接状态，重新开启时恢复查找。退到后台停止主动自动扫描，并取消尚未建立的自动连接；已建立的连接沿用既有处理。本次不承诺 App 被终止或挂起后仍能持续扫描、重连。
- 手动「断开设备」「取消连接」或「停止搜索」会暂停本次主界面的自动连接；返回前台或切换蓝牙不会立即把它重新连上。点击搜索、主动选择设备，或重新启动 App 后可继续。
- 「忘记设备」将该 UUID 加入本地自动连接排除名单，重启仍有效。它仍可被手动搜索到；主动选择连接后移除排除。

## 权限

自动启动仅限已经允许蓝牙访问的用户。首次安装或尚未授权时，请在「监测与设备」主动搜索并完成 iOS 蓝牙授权；不会在刚进入首页时弹出首次权限申请。没有增加 HealthKit 或其他权限，不改变原有上传开关，也没有把连接功能变成后台强制采集。

## 文件

| 文件 | 改动 |
| --- | --- |
| `sleeptongshu/BIOAutoConnection.swift` | 目标识别、最近设备优先、手动暂停、排除与退避策略 |
| `sleeptongshu/RingScanner.swift` | 前台自动查找、系统找回 UUID、扫描发现自动连接、意外断开重试及连接保存 |
| `sleeptongshu/RememberedDevice.swift` | 保存被忘记设备的自动连接排除 UUID，兼容旧设备记录 |
| `sleeptongshu/BIOAutoConnectionLifecycle.swift`、`SleepTongshuApp.swift` | 复用主界面生命周期并观察专用设备会话的忙碌状态；独立修饰器避免增加原主界面的编译复杂度 |
| `sleeptongshu/MonitoringView.swift` | 离开设备页停止扫描时保留后续自动查找能力 |
| `sleeptongshuTests/BIOAutoConnectionTests.swift` | 8 项目标与重连策略测试 |
| 普通工程、`Configuration/VeepooRing.xcconfig` | 版本 0.6.8（42），原签名配置修改保留 |

没有改动睡眠算法、BIA 数据模型或 Web 服务；Web 无需部署。

## 验证

36 项单元测试通过：`BIOAutoConnectionTests`、`BluetoothAccessTests`、`WearableProtocolTests`、`WearableHistoryTests`。涵盖首次名称识别、保存的 UUID 优先、同名设备隔离、空广告名称、手动暂停、重复广播无法绕过重试间隔、成功后清除失败计数、忘记设备排除的持久化和旧设备记录兼容，以及原有蓝牙读取/协议/历史解码回归。

设备页 2 项界面回归通过：原有步数与体征入口、睡眠设备记录、系统健康读取及手动来源选择保留。

最终源码的普通工程模拟器与戒指工程 iOS 无签名构建均通过，两个产物版本均为 0.6.8（42）。最初的主界面长表达式编译失败已通过独立生命周期修饰器解决。结果位于本地 `work/bio-auto-connect-final.xcresult`、`work/bio-auto-connect-build.log`、`work/bio-auto-connect-ring-verified.log`，未将早期失败构建记为通过。

以上策略单元测试不模拟成功的真实蓝牙连接。界面测试保留原有 DEBUG 测试输入，并关闭真实自动扫描，避免测试误连附近设备。

### iPhone 实测（2026-12-08）

- 戒指工程使用现有开发签名完成 iOS 真机构建，安装包签名校验通过，HealthKit、麦克风与运动用途说明均存在。直接覆盖升级同一 Bundle ID，手机确认安装名称为「桐深睡眠」、版本 0.6.8（42）；没有卸载旧 App。
- 安装前备份本 App 沙盒到本机被 Git 忽略的 `work/v068-phone-before`。升级后按本地记录 ID 核对，原有 91 条睡眠记录全部保留；首轮同步后共 95 条，新增 4 条。备份、原始报告及设备标识不提交 Git。
- 正常启动，没有使用 UI 测试参数或示例输入，也没有主动点选设备。06:02:28 UTC 生成新的 BIO-7349 接入报告，读取电量 49%，采集到 142 包原始信号；06:06:49 UTC 首轮结束，共收到 2,672 条历史记录，包括健康与睡眠输入 2,623 条、心电 7 条、心跳间隔 40 条、体成分历史 2 条。这些是协议记录数，不代表睡眠晚数或本次完成了新的 BIA 测量。
- 首轮结束后正常重启 App，06:07:07 UTC 再次生成新的 BIO-7349 报告，无需选择设备即重新连接，读取电量 47%，再次采集到 142 包原始信号。两次启动后均检查到 App 进程仍在运行，测试期间没有重新输入账号密码。
- 历史健康、心电、心跳间隔与 BIA 通道返回部分记录，不能声称完整覆盖。独立光学脉搏波、血氧、温度、转动信号与三轴加速度历史请求被设备拒绝；这不等于健康历史包中没有相关字段，也不能据此填补缺失数据。
- 本次确认了已保存 BIO 的正常启动自动连接及重启重连。首次未保存设备的发现连接、系统蓝牙关开、离开范围再返回、手动暂停与忘记设备、同名设备竞争、长时间后台及系统终止行为仍待单独真机复核；不将策略单元测试视作这些场景的硬件验证。

本地签名构建与安装结果保存在被 Git 忽略的 `work/v068-phone-signed-build.log`、`work/v068-install-result.json`。为保留工作区原有未提交配置，安装使用本机临时配置引用已提交的隐私用途说明及 entitlements；临时引用已从工程配置移除，没有修改仓库签名团队或上传配置文件。

```sh
export DEVELOPER_DIR=/Users/ts/Downloads/Xcode.app/Contents/Developer
xcodebuild test -project sleeptongshu.xcodeproj -scheme sleeptongshu \
  -destination 'platform=iOS Simulator,name=sleeptongshu Compact UI' \
  -only-testing:sleeptongshuTests/BIOAutoConnectionTests \
  -only-testing:sleeptongshuTests/BluetoothAccessTests \
  -only-testing:sleeptongshuTests/WearableProtocolTests \
  -only-testing:sleeptongshuTests/WearableHistoryTests \
  -only-testing:sleeptongshuUITests/DeviceDashboardUITests CODE_SIGNING_ALLOWED=NO
xcodebuild build -project sleeptongshu-Ring.xcodeproj -scheme sleeptongshu-Ring \
  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO
```

## 真机复核步骤

1. 使用现有签名安装 0.6.8，登录并保持 App 前台，确保蓝牙已允许、BIO 有电且在附近。若配套 App 正在独占同步，先结束其同步，无需解绑或恢复出厂设置。
2. 未保存过此 BIO 时，检查发现后是否无需点选就进入连接、服务检查和真实数据读取；确认保存的设备中出现它。
3. 重启 App、离开再回前台、关闭再打开系统蓝牙，分别检查是否按保存 UUID 自动重连。
4. 走出范围并返回，核对断线、超时、退避重试；不能出现多个并发连接或把旧电量标为当前值。
5. 手动断开后等待至少一分钟，确认不会立刻自动重连；点击搜索，检查重新发现目标时恢复自动连接。
6. 忘记设备后重启 App，确认不再自动连接该 UUID；主动搜索并选择后，确认可再次保存并自动连接。
7. 若有同名设备，确认优先原保存 UUID；戒指同步或加密设备专用会话期间不能被 BIO 自动查找抢占。
8. 已连接后到睡眠页核对实际读到的日期和记录，未读到数据时不能仅凭连接显示同步成功。
