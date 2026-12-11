# 桐深睡眠 0.6.13 (47) · 音乐与自然声

## 本轮范围

保留现有播放器入口、24 张卡片与四种睡眠场景。不修改呼吸指导音、开场音、BIA、睡眠统计或后端。

- 12 首无歌词音乐作品节选：钢琴、竖琴/弦乐、吉他及轻氛围。
- 10 段自然录音：林间、河流、炉火、虫鸣、屋檐雨、滴水、窗边雨、两种水岸浪声、旷野风声。
- 原第 22 项宽频白噪改为粉噪，第 23 项保留棕噪，合成音不标成实地录音。
- 筛选改为“降频放松 / 屏蔽噪音 / 安抚情绪”；前者是放松入口名称，不表示测得或改变了脑电频率。保留“入睡前 / 夜里醒 / 醒得早 / 睡得浅”四个推荐入口。分组为主观听感选择，不承诺改善睡眠。
- 延续现有插画风格，原音乐卡改成自然录音的 6 个封面同步改为林间、河流、炉火、草地夜色、檐雨、水滴。
- App 不增加署名/许可文字、授权入口或授权弹窗。素材均选 CC0，来源和许可记录只用于项目维护。

## 来源核对

最终使用的 22 项外部素材均在作品页标为 CC0；逐项作者、作品名、作品页、下载地址、原始文件 SHA256、处理后 SHA256、时长与变更记录见 `sleeptongshu/SleepAudioCatalog.json`。同页的公开元数据文本留存于 `docs/audio/evidence/`；CC0 全文留存于本目录。

没有使用此前筛选的 CC BY 音乐；需要署名的录音也未进入最终资源。未使用 Pixabay / YouTube 的下载权限或许可不明确素材；“平台免费商用”不能替代单条音源的分发授权核对。素材来源记录不意味着作者为本 App 背书。

## 音频处理

- 素材为节选循环，不冒充完整长曲。App 启动/播放不请求第三方网站，离线直接加载 AAC 本地文件。
- 用 macOS AVFoundation 解码源文件；自然音两级柔和低通，降低尖锐高频；孤立爆裂/水滴做软压缩。
- BS.1770 K-weighting、400ms 块、100ms 步长、绝对/相对门限，目标约 -25 LUFS；样本峰值优先限制在 0.45。此为本地实现的测量，不冒称第三方认证或保证实际耳机声压。
- 自然录音保持原速。节拍明显较快的音乐保持音高减速：Catmint/Serenade 约 90→75 BPM，Forget Me Not 约 100→75 BPM，Yoiyami 约 92→75 BPM。其余音乐包含自由速度或弱节拍，不虚标“全部精确 60–80 BPM”。最终是否足够平稳仍需人工试听确认，自动节拍估计不能替代音乐审听。
- 循环最多 2.5 秒等功率交叉淡化；海浪将同一来源的多段浪涌衔接后循环，保持两个来源独立。短素材重复周期仍比长环境录音短，详见资源时长。
- 播放开始轻柔淡入；保留关闭定时和最后 10 秒渐弱停止、暂停/恢复、后台锁屏控制、中断处理，以及与手机录音互斥。

## 重建资源

在仓库根目录执行：

```sh
python3 tools/prepare_cc0_audio.py
DEVELOPER_DIR=/Users/ts/Downloads/Xcode.app/Contents/Developer xcrun swiftc -O tools/prepare_sleep_audio.swift -o work/prepare-sleep-audio
work/prepare-sleep-audio
```

下载源和处理中间文件在被忽略的 `work/sleep-audio-cc0/`，打包文件在 `sleeptongshu/SleepAudio/`。下载按 Range 校验分段长度；WAV/MP3 可只取明确节选，Ogg/FLAC 取完整文件。不要把网络失败的中间文件手动标成完成。

## 验证

- 15 项单元/集成测试通过：资源完整性/唯一性、CC0 类型、AAC 解码、时长、非静音、峰值、循环接缝、播放/暂停/换曲/停止、定时归属、录音互斥、四场景覆盖与24封面区分度。
- 首轮检查发现虫鸣的解码边界跳变偏大，降低其高频截止点后重做；接缝检测同时比较录音自身的相邻采样变化及绝对峰值，避免把正常高频波形误判为断裂。修正后全组通过。
- 模拟器与 BIO 真机构建通过。0.6.13（47）覆盖安装并正常启动，升级后睡眠和体成分记录数量未减少，数据库完整性检查通过。未卸载或重置 App。
- 2 项 UI 回归通过：深浅色播放/暂停/停止与三类筛选、四场景推荐入口。截图已检查，位于 `docs/screenshots/v0613/`，只使用测试内容；App 页面未出现授权或署名入口。
- 自动检查不能证明每首音乐都符合每个人的听感；固定60–80 BPM仅适用于能可靠识别拍点的片段，自由速度/弱节拍作品仍须试听筛选。耳机/蓝牙实际听感及完整30分钟后台定时尚未作为本轮真机验收完成。

## 素材索引

|编号|App 名称|原作品 / 录音|来源|
|---|---|---|---|
|1|月光慢板|Piano Melody Solo 18|[作品页](https://opengameart.org/content/piano-melody-solo-18)|
|2|静夜琴语|Piano Melody Solo 19|[作品页](https://opengameart.org/content/piano-melody-solo-19)|
|3|午后小憩|Afternoon Nap|[作品页](https://opengameart.org/content/afternoon-nap)|
|4|薄荷月色|Catmint in C Major|[作品页](https://opengameart.org/content/catmint)|
|5|摇篮小调|Lullaby|[作品页](https://opengameart.org/content/lullaby-0)|
|6|勿忘晚安|Forget Me Not in F Major|[作品页](https://opengameart.org/content/forget-me-not)|
|7|弦间小夜曲|Serenade|[作品页](https://opengameart.org/content/serenade-guitar)|
|8|午夜的梦|A Midnight's Dream|[作品页](https://opengameart.org/content/a-midnights-dream)|
|9|微光初醒|First Light Particles|[作品页](https://opengameart.org/content/first-light-particles-%E2%80%93-cc0-atmospheric-pianoambient-track)|
|10|深蓝夜色|Yoiyami-core Theme|[作品页](https://opengameart.org/content/yoiyami-core-theme-%E2%80%93-deep-blue-ambient-piano)|
|11|云间长息|Vaporware|[作品页](https://opengameart.org/content/calm-piano-1-vaporware)|
|12|落日晚步|Sunset Walk|[作品页](https://opengameart.org/content/sunset-walk-ambient-quiet-sweet-loop)|
|13|林间远鸣|Park ambience birds|[作品页](https://opengameart.org/content/park-ambiences)|
|14|小河缓流|Park ambience river|[作品页](https://opengameart.org/content/park-ambiences)|
|15|炉火微光|Fireplace sound loop|[作品页](https://opengameart.org/content/fireplace-sound-loop)|
|16|夏夜虫鸣|Crickets ambient noise|[作品页](https://opengameart.org/content/crickets-ambient-noise-loopable)|
|17|檐下雨滴|Rain gutter loop|[作品页](https://opengameart.org/content/rain-gutter-loop)|
|18|洞中滴水|Dripping Water Loop|[作品页](https://opengameart.org/content/dripping-water-loop)|
|19|窗边细雨|Rain loopable - 1|[作品页](https://opengameart.org/content/rain-loopable)|
|20|缓潮海岸|Alkai Beach|[作品页](https://opengameart.org/content/beach-ocean-waves)|
|21|岸边轻浪|Water waves|[作品页](https://opengameart.org/content/water-waves)|
|22|旷野轻风|Park ambience wind|[作品页](https://opengameart.org/content/park-ambiences)|
