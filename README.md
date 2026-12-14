<p align="center">
  <img src="NCUT%20Network%20Traffic/Assets.xcassets/AppIcon.appiconset/icon_256x256.png" width="104" alt="NCUT Network Traffic 图标">
</p>

<h1 align="center">NCUT Network Traffic</h1>

<p align="center">
  在 Mac 菜单栏查看北方工业大学校园网余量，点开就能回顾每天用了多少流量。
</p>

<p align="center">
  <a href="https://github.com/sixiaolong1117/NCUT-Network-Traffic/actions/workflows/release.yml"><img src="https://github.com/sixiaolong1117/NCUT-Network-Traffic/actions/workflows/release.yml/badge.svg?branch=master" alt="构建与发布"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-333333?logo=apple&amp;logoColor=white" alt="macOS 14 及以上">
  <img src="https://img.shields.io/badge/SwiftUI-861B54?logo=swift&amp;logoColor=white" alt="SwiftUI">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-861B54" alt="MIT 许可证"></a>
</p>

<p align="center">
  <a href="https://github.com/sixiaolong1117/NCUT-Network-Traffic/releases"><strong>下载发布版</strong></a> ·
  <a href="#快速上手">快速上手</a> ·
  <a href="#从源码构建">从源码构建</a> ·
  <a href="https://github.com/sixiaolong1117/NCUT-Network-Traffic/issues">反馈问题</a>
</p>

<p align="center">
  <img src="docs/screenshots/calendar.png" width="336" alt="浅色模式的用量日历，颜色越深表示当天用量越高">
  &nbsp;&nbsp;
  <img src="docs/screenshots/week.png" width="336" alt="深色模式的近 7 日用量，展示今日与昨日对比、每日柱状图和近 7 日合计">
</p>

<p align="center">
  <sub>浅色 · 用量日历　｜　深色 · 近 7 日用量（模拟数据）</sub>
</p>

## 快速上手

1. 在 [Releases](https://github.com/sixiaolong1117/NCUT-Network-Traffic/releases) 下载 macOS 版 ZIP，解压后将 `NCUT Network Traffic.app` 拖入「应用程序」。需要 macOS 14 或更高版本。
2. 连接 `NCUT` 或 `NCUT-AUTO`，打开应用。若菜单栏显示「未登录」，点击面板中的「登录页」，在浏览器完成校园网认证。
3. 点击更新时间旁的刷新按钮。菜单栏会显示普通余量与套餐余量之和，例如 `54.1G`。应用每 5 分钟自动刷新，Mac 唤醒时也会查询一次。

> [!NOTE]
> 本项目是个人非官方作品，与北方工业大学及学校网络中心无关。发布包采用临时签名，未经 Apple 公证。若 macOS 提示无法验证开发者，请先核对下载来源和发布页说明。

<details>
<summary>如何让应用随 Mac 登录自动启动？</summary>

打开面板底部的「登录时自动启动」开关。如需批准，点击面板中的提示前往系统设置允许该登录项。此选项默认关闭，仅控制应用启动，校园网认证仍由你在浏览器中完成。

</details>

## 查看用量

**用量日历**　点击菜单栏余量，默认打开当月日历。用左右箭头翻月，悬停查看每日用量，点击日期可保留选中状态。

**近 7 日**　点击日历右下角的「近 7 日」，对比今天和昨天的用量，查看每日柱状图和近 7 日合计。点击右下角的「用量日历」可回到刚才浏览的月份。

| 日历标记 | 含义 |
| :--- | :--- |
| 浅粉到深酒红 | 颜色越深，用量越大。各月使用相同刻度，最深一档为每天 4 GB 及以上 |
| 灰色实心格 | 当天记录的用量为 0，若发生充值可查看详情 |
| 空心格 | 没有记录，或缺少计算用量所需的基准值 |
| `*` | 两次记录之间有缺失日期，估算值包含这段时间的用量 |

<details>
<summary>为什么今天的用量和校园网显示的已用量对不上？</summary>

面板顶部的已用量来自校园网接口。日历按账号在相邻记录间的总余量差值估算，包含其他设备的消耗。首次查询只能建立基准，应用未运行时也不会补录每天的数据。

跨月后，应用改用当月首个记录日的首次和末次余量计算当天用量。只有一条记录时，用量显示为未知。月度合计只累加可以计算的记录。

</details>

## 隐私与数据

- **只读查询**　应用通过校园网的 `rad_user_info` 接口查询流量，不收集或保存密码，不代为登录。
- **本地历史**　每日余量快照保存在 `~/Library/Application Support/NCUT Network Traffic/daily.json`，用于绘制图表和日历。历史文件不包含学号或 IP 地址。
- **分享截图**　面板会显示设备 IP。发布截图前，请遮挡学号、IP 和其他个人信息。

## 从源码构建

使用支持此工程格式的 Xcode（项目使用 Xcode 27.2）。

```sh
git clone https://github.com/sixiaolong1117/NCUT-Network-Traffic.git
cd NCUT-Network-Traffic
open "NCUT Network Traffic.xcodeproj"
```

在 **Signing & Capabilities** 中选择自己的 Team，运行目标选 **My Mac**。按 `⌘R` 运行，按 `⌘U` 执行单元测试。

## 参与贡献

欢迎提交 [Issue](https://github.com/sixiaolong1117/NCUT-Network-Traffic/issues) 或 Pull Request。反馈问题时请附上 macOS 版本、应用版本和复现步骤。

- 请勿发布真实学号、完整 IP 或原始接口响应全文。包含敏感信息的内容会被移除。
- 项目不接受自动登录、密码存储或更改认证流程的贡献。
- 请勿使用「破解」「绕过」「免费流量」等误导性表述。

## 许可证

本项目采用 [MIT 许可证](LICENSE)，仅供学习交流。使用本工具产生的后果由使用者自行承担。
