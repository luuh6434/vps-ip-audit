# vps-ip-audit

一款轻量、零依赖的 VPS 新机 IP 体检脚本，专为 **AI 服务（Gemini / Antigravity / ChatGPT / Claude / Grok）** 与 **Google 防“送中”** 场景设计，并集成 [IPQuality (IP.Check.Place)](https://github.com/xykt/IPQuality) 多库纯净度与 400+ 黑名单扫描。

## 为什么需要它？

许多第三方 IP 数据库（如 MaxMind、IPinfo）显示为原生美国 IP，但 **Google 内部 GeoIP 数据库**可能已将该 IP 标记为未知/受限地区（俗称“送中”，表现为 `vXmutd="ZZ"`、时区偏移 `-480`），导致 Gemini 和 Antigravity 提示“不支持你所在的地区”。

实测发现：**被送中的 IP 上，YouTube 地区、AI Studio 跳转、IPQuality 的 Gemini 检测仍可能显示正常**，因此本脚本直接读取 Gemini 页面中 Google 后台下发的地区判定字段作为主判据。

## 一键运行

```bash
# 完整体检（Google 防送中 + AI 实测 + IPQuality 全库扫描）
bash <(curl -sL https://raw.githubusercontent.com/luuh6434/vps-ip-audit/main/vps_audit.sh)

# 快速体检（约 10 秒，跳过 IPQuality 全库扫描）
bash <(curl -sL https://raw.githubusercontent.com/luuh6434/vps-ip-audit/main/vps_audit.sh) --fast

# 在本机通过代理测试任意节点（完整模式建议 http 代理）
bash <(curl -sL https://raw.githubusercontent.com/luuh6434/vps-ip-audit/main/vps_audit.sh) --fast -x http://127.0.0.1:7890
```

## 参数与退出码

| 参数 | 说明 |
| :--- | :--- |
| `--fast` | 快速模式，跳过 IPQuality 的全库与黑名单扫描 |
| `-4`, `--ipv4-only` | 仅检测 IPv4 |
| `-x`, `--proxy <URL>` | 通过指定代理执行检测 |
| `-v`, `--version` | 显示版本 |
| `-h`, `--help` | 显示帮助 |

退出码：`0` 通过 / `1` 不通过 / `2` 参数、依赖或网络错误，便于批量自动化验机。

## 判定逻辑

| 判据 | 来源 | 作用 |
| :--- | :--- | :--- |
| `vXmutd` 国家代码 | Gemini 页面 `WIZ_global_data` | **主判据**：`ZZ`/`CN`/`HK`/`MO`/`RU` 等 → 不通过 |
| `rtQCxc` 时区偏移 | 同上 | **主判据**：IP 不在东八区却返回 `-480` → 不通过 |
| `nGHF0e` / `DzwJrb` | 同上 | 仅参考：`DzwJrb` 会随 A/B 实验波动；`nGHF0e=false` 只给出提醒 |
| OpenAI API | `api.openai.com` | `401` 正常、`403` 地区封锁 → 不通过；连接失败仅提醒 |
| Claude API | `api.anthropic.com` + CF trace | `405/401` 正常，否则提醒（`claude.ai` 网页存在 CF 指纹盾，易误报故不采用） |

> [!NOTE]
> 上述 Google 字段是前端混淆键名，可能随 Google 版本更新而变化。若脚本无法解析，会显示“无法判定”并提醒，而不会误判失败；届时请以浏览器实测为准并提交 Issue。

## 环境要求

`bash` + `curl`（以及系统自带的 `grep`、`awk`、`cut`、`tr`），兼容 Ubuntu / Debian / CentOS / Rocky / AlmaLinux / macOS。完整模式下 IPQuality 会以 `-y` 自动安装其所需依赖。

## License

MIT
