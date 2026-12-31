# vps-ip-audit

一款轻量、零依赖的 VPS 新机 IP 体检脚本，专为 **AI 服务（Gemini / Antigravity / ChatGPT / Claude / Grok）** 与 **Google 防“送中”** 场景设计，并集成 [Check.Place (IPQuality)](https://github.com/xykt/IPQuality) 多库纯净度与 400+ 黑名单扫描。

## 为什么需要它？

许多第三方 IP 数据库（如 MaxMind、IPinfo）显示为原生美国 IP，但 **Google 内部 GeoIP 数据库**可能已将该 IP 段标记为未知/受限地区（俗称“送中”，表现为 `vXmutd="ZZ"`、时区偏移 `-480`），导致实际使用时 Gemini 和 Antigravity 均提示“不支持你所在的地区”。

本脚本直接读取 Google 后台真实地区判定字段，配合双栈（IPv4/IPv6）检测、主流 AI 接口实测和 `Check.Place` 全库体检，帮助你在买完 VPS 的第一时间快速决定**保留还是退款/换 IP**。

## 一键运行

### 1. 完整体检（含 Google 防送中 + AI 实测 + Check.Place 全库扫描）
```bash
bash <(curl -sL https://raw.githubusercontent.com/luuh6434/vps-ip-audit/main/vps_audit.sh)
```

### 2. 快速体检（约 10 秒，跳过 Check.Place 全库扫描）
```bash
bash <(curl -sL https://raw.githubusercontent.com/luuh6434/vps-ip-audit/main/vps_audit.sh) --fast
```

### 3. 通过本地代理测试任意节点
```bash
bash <(curl -sL https://raw.githubusercontent.com/luuh6434/vps-ip-audit/main/vps_audit.sh) --fast -x http://127.0.0.1:7890
```

## 参数说明

| 参数 | 说明 |
| :--- | :--- |
| `--fast` | 快速模式（约 10 秒），跳过 `Check.Place` 的全库与 400+ 黑名单扫描 |
| `-4`, `--ipv4-only` | 仅检测 IPv4（跳过 IPv6 探测） |
| `-x`, `--proxy <URL>` | 通过指定 HTTP/SOCKS5 代理执行检测 |
| `-v`, `--version` | 显示脚本版本 |
| `-h`, `--help` | 显示帮助信息 |

## 检测项目

1. **基础网络 & 归属属性**：IPv4 / IPv6、国家城市、ASN、ISP 名称、`ip-api` 机房/代理标记。
2. **Google 真实地区 & 防送中专项检测（IPv4 & IPv6 双栈）**：
   * `vXmutd`：Google 内部判定的真实国家代码（`ZZ`/`CN`/`HK` 为受限）
   * `rtQCxc`：Google 内部判定的时区偏移（非东八区 IP 若返回 `-480` 说明存在隐性送中）
   * `DzwJrb` / `nGHF0e`：Gemini 地区可用开关
   * YouTube 识别地区、Google AI Studio 跳转状态、Antigravity 连通性
3. **主流 AI 平台实测**：OpenAI API、ChatGPT Web & Cloudflare 地区、Anthropic (Claude) API & Cloudflare 地区、Grok Web。
4. **多库纯净度与黑名单**：调用 `Check.Place -I` 聚合 IPinfo、ipregistry、Scamalytics、AbuseIPDB、400+ 黑名单与流媒体解锁检测。
5. **自动验收结论**：汇总所有红线项，直接输出 `[通过]` 或 `[不通过]` 建议。

## 环境要求

仅需标准 `bash` 与 `curl`（以及系统自带的 `grep`、`awk`、`cut`、`tr`），兼容 Ubuntu / Debian / CentOS / Rocky / AlmaLinux / macOS。

## License

MIT
