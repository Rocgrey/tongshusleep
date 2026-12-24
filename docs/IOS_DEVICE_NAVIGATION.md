# iOS 监测导航与耳机、穿戴设备

- 助眠工具 → 今晚晚安卡 → 连接蓝牙耳机：页面优先展示 iOS 当前输出，以及 L6 是否仅可用于音频输入。下面的扫描仅列出正在广播且可连接的 L6 BLE 设备；经典蓝牙耳机的音频配对由 iPhone 管理，已连接的音频设备不一定出现在 BLE 列表。
- 用户中心 → 监测与设备 → 设备监测使用同一导航栈全屏进入，左上角逐级返回。睡眠首页的模块弹窗入口保持不变。
- 晚安卡直接进入设备监测或手机监测子页；返回回到晚安卡。监测与设备入口的三个功能纵向排列，不再使用分段控件。返回使用同一导航栈，弹窗另有关闭按钮。
- 普通 App 保留 BIO-7349 同步。E910 的 Veepoo 自扫描交接沿用 `sleeptongshu-Ring.xcodeproj` 中的厂商适配；只有匹配数据服务并通过 SDK 验证才读取。不以名称宣称兼容，也未为未核实的 V3 固件切换协议。
- HK90 读取使用用户提供的 `QCBandSDK.framework`，只对匹配 SDK 服务的已连接设备显示读取按钮。使用 Demo 的全天历史接口读取最近 7 天、只导入主睡眠，必要时回退到主睡眠历史接口。采用历史模型的 `happenDate` / `endTime`，区分传输失败、空历史与校验失败。未佩戴、未知阶段与时间缺口标为未记录；不填补体征、不导入小睡、不写设备设置。
- HK90 体征使用独立的「同步 HK90 体征」入口，按 SDK 接口顺序读取最近 7 天的定时心率、血氧、HRV 和压力，不更改测量开关。有效样本保存在「体征记录」。登录并启用自动同步后，经原有设备快照接口上传，可在管理后台「睡眠与步数 → 体征」按设备和日期查看。

## 构建

HK90 可选框架（arm64 真机静态库）：将附件中的 `QCBandSDKDemo/QCBandSDKDemo/libs/QCBandSDK.framework` 放在 `Vendor/QCBand/`，使用 `Configuration/QCBand.example.xcconfig` 作为本地 `Configuration/QCBandLocal.xcconfig`。两者均被 Git 忽略；没有配置时，常规构建继续工作，但不读取 HK90 历史。模拟器不链接真机厂商 SDK。

同一真机包使用 E910 与 HK90 时，构建 `sleeptongshu-Ring.xcodeproj` 的 `sleeptongshu-Ring` scheme，保留现有 Veepoo 依赖，并把附件的 `iOS_sdk_source/Framework/2.2.XX.15` 放在框架搜索路径的首位。项目沿用原有 Bundle ID；开发签名使用本机配置。

真机目标的链接与转换测试不能代替实际穿戴核对。在 L6、E910、HK90 分别连接实物后，验证音频输出、固件兼容性及主睡眠时间段是否与厂家 App 一致。
