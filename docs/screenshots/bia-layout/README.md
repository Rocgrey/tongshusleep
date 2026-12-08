# BIA 模拟器界面 · 2026-12-08

全部报告数值来自原有 DEBUG `BIAFixtures`，通过 `-ui-testing-bia-report` 启动；没有真实测量、没有写入生产数据。引导截图无报告且未连接设备，测量按钮因此禁用。

主要截图为 iPhone 17e 模拟器实际运行结果。展开次要指标和缺失项截图来自 Compact UI（375 × 667 pt）界面测试。浅色大字体使用辅助功能 XXXL，允许正常滚动，不缩小正文冒充适配。

## 大指标样式

![DEBUG 示例 · 体脂肪率大指标](bia-featured-metric.png)

## 分段条

![DEBUG 示例 · 水分率范围与保留的谨慎文案](bia-reference-bar.png)

## 历史报告

![DEBUG 示例 · 历史读取时间及来源](bia-history-list.png)

## 固定测量入口

![无报告且设备未连接 · 放大插画及底部测量按钮](bia-bottom-measurement-guide.png)

## 其他检查

- [放大的双环概览 · DEBUG 示例](bia-report-synthetic-dark.png)
- [浅色辅助功能 XXXL · DEBUG 示例](bia-synthetic-light-accessibility.png)
- [浅色辅助功能 XXXL 提示页](bia-light-accessibility-help.png)
- [展开次要指标 · DEBUG 示例](bia-expanded-secondary-metrics.png)
- [全部模式缺失理想体重仍显示 — · DEBUG 示例](bia-all-metrics-missing-kept-empty.png)

结构、改动文件和构建命令见 [展示调整说明](../../BIA_REPORT_LAYOUT_20261208.md)。
