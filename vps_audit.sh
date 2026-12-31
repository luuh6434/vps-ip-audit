#!/usr/bin/env bash
# ==============================================================================
# vps_audit.sh - VPS IP Purity, AI Unlock & Google GeoIP (Anti-CN) Audit Tool
# License: MIT
# ==============================================================================
set -u

VERSION="1.0.0"

# Disable ANSI colors when stdout is not a TTY or NO_COLOR is set
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  GREEN="\033[32m"
  RED="\033[31m"
  YELLOW="\033[33m"
  CYAN="\033[36m"
  BOLD="\033[1m"
  RESET="\033[0m"
else
  GREEN=""
  RED=""
  YELLOW=""
  CYAN=""
  BOLD=""
  RESET=""
fi

UA="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
FAST_MODE=0
IPV4_ONLY=0
PROXY=""
CURL_PROXY=()
CHECKPLACE_PROXY=()
FAIL_REASONS=()
WARN_REASONS=()

usage() {
  cat <<'EOF'
VPS IP 可用性、纯净度与 Google 防送中检测脚本

用法:
  vps_audit.sh [选项]

选项:
  --fast           快速模式（约10秒，跳过 Check.Place 全库及400+黑名单扫描）
  -4, --ipv4-only  仅检测 IPv4（跳过 IPv6 探测）
  -x, --proxy URL  通过指定代理测试（例: http://127.0.0.1:7890 或 socks5://127.0.0.1:1080）
  -v, --version    显示版本号
  -h, --help       显示帮助信息

示例:
  ./vps_audit.sh
  ./vps_audit.sh --fast
  ./vps_audit.sh --fast -x http://127.0.0.1:7890
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --fast)
      FAST_MODE=1
      shift
      ;;
    -4|--ipv4-only)
      IPV4_ONLY=1
      shift
      ;;
    -x|--proxy)
      if [ $# -lt 2 ] || [ -z "${2:-}" ]; then
        echo "错误: $1 需要指定代理地址，例如 -x http://127.0.0.1:7890" >&2
        exit 1
      fi
      PROXY="$2"
      shift 2
      ;;
    -v|--version)
      echo "vps_audit.sh v${VERSION}"
      exit 0
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "错误: 未知参数 '$1'，使用 -h 查看帮助" >&2
      exit 1
      ;;
  esac
done

for cmd in curl grep awk cut tr; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "错误: 缺少必要命令 '$cmd'，请先安装后重试。" >&2
    exit 1
  fi
done

if [ -n "$PROXY" ]; then
  CURL_PROXY=(-x "$PROXY")
  CHECKPLACE_PROXY=(-x "$PROXY")
fi

print_title() {
  echo -e "\n${CYAN}${BOLD}============================================================"
  echo -e "  $1"
  echo -e "============================================================${RESET}"
}

is_utc8_region() {
  case "${1:-}" in
    CN|HK|MO|TW|SG|MY|PH|BN|MN|AU) return 0 ;;
    *) return 1 ;;
  esac
}

is_google_ai_blocked_country() {
  case "${1:-}" in
    ""|ZZ|CN|HK|MO|RU|BY|KP|IR|SY|CU) return 0 ;;
    *) return 1 ;;
  esac
}

check_google_stack() {
  local PROTO="$1" # -4 or -6
  local LABEL="$2"
  local EXPECTED_COUNTRY="${3:-}"
  local HTML
  HTML=$(curl "$PROTO" ${CURL_PROXY[@]+"${CURL_PROXY[@]}"} -sL --max-time 10 -A "$UA" -H "Accept-Language: en-US,en;q=0.9" "https://gemini.google.com/app" 2>/dev/null || true)

  if [ -z "$HTML" ]; then
    echo -e "  [$LABEL] ${RED}无法连接 gemini.google.com${RESET}"
    [ "$PROTO" = "-4" ] && FAIL_REASONS+=("IPv4 无法连接 Gemini")
    return
  fi

  local G_COUNTRY G_TZ G_ALLOW1 G_ALLOW2
  G_COUNTRY=$(echo "$HTML" | grep -oE '"vXmutd":".{0,25}' | grep -oE '\\"[A-Z]{2}\\"' | tr -d '\\"' | head -n 1 || true)
  G_TZ=$(echo "$HTML" | grep -oE '"rtQCxc":-?[0-9]+' | cut -d: -f2 | head -n 1 || true)
  G_ALLOW1=$(echo "$HTML" | grep -oE '"DzwJrb":(true|false)' | cut -d: -f2 | head -n 1 || true)
  G_ALLOW2=$(echo "$HTML" | grep -oE '"nGHF0e":(true|false)' | cut -d: -f2 | head -n 1 || true)

  echo "  [$LABEL] Google 判定国家 (vXmutd) : ${G_COUNTRY:-未知}"
  echo "  [$LABEL] Google 判定时区 (rtQCxc) : ${G_TZ:-未知}  (480=美西, 300=美东, -540=日韩, -480=东八区)"
  echo "  [$LABEL] Gemini 可用开关          : DzwJrb=${G_ALLOW1:-?} / nGHF0e=${G_ALLOW2:-?}"

  local TZ_MISMATCH=0
  if [ "$G_TZ" = "-480" ] && [ -n "$EXPECTED_COUNTRY" ] && ! is_utc8_region "$EXPECTED_COUNTRY"; then
    TZ_MISMATCH=1
  fi

  if { [ "$G_ALLOW2" = "true" ] || [ "$G_ALLOW1" = "true" ]; } && ! is_google_ai_blocked_country "$G_COUNTRY" && [ "$TZ_MISMATCH" -eq 0 ]; then
    echo -e "  [$LABEL] 判定结果 : ${GREEN}[通过] 未被 Google 送中，Gemini / Antigravity 可用${RESET}"
  else
    echo -e "  [$LABEL] 判定结果 : ${RED}[失败] 已被 Google 送中或位于不支持地区！${RESET}"
    if [ "$PROTO" = "-4" ]; then
      FAIL_REASONS+=("IPv4 已被 Google 送中或地区受限 (国家=${G_COUNTRY:-?}, 时区=${G_TZ:-?}, nGHF0e=${G_ALLOW2:-?})")
    else
      WARN_REASONS+=("IPv6 已被 Google 送中或地区受限（代理出站建议禁用或避开 IPv6）")
    fi
  fi
}

echo -e "${BOLD}VPS IP Audit v${VERSION}${RESET}  |  $(date '+%Y-%m-%d %H:%M:%S %Z')"
[ -n "$PROXY" ] && echo -e "代理模式 : ${YELLOW}${PROXY}${RESET}"

print_title "一、基础网络 & 归属属性 (IPv4 / IPv6)"
IPINFO=$(curl -4 ${CURL_PROXY[@]+"${CURL_PROXY[@]}"} -s --max-time 8 https://ipinfo.io/json 2>/dev/null || true)
IPV4=$(echo "$IPINFO" | grep -oE '"ip": *"[^"]+"' | cut -d'"' -f4 || true)
COUNTRY=$(echo "$IPINFO" | grep -oE '"country": *"[^"]+"' | cut -d'"' -f4 || true)
CITY=$(echo "$IPINFO" | grep -oE '"city": *"[^"]+"' | cut -d'"' -f4 || true)
ORG=$(echo "$IPINFO" | grep -oE '"org": *"[^"]+"' | cut -d'"' -f4 || true)
TZ=$(echo "$IPINFO" | grep -oE '"timezone": *"[^"]+"' | cut -d'"' -f4 || true)

IPAPI=$(curl -4 ${CURL_PROXY[@]+"${CURL_PROXY[@]}"} -s --max-time 6 "http://ip-api.com/json/?fields=isp,hosting,proxy,mobile" 2>/dev/null || true)
ISP_NAME=$(echo "$IPAPI" | grep -oE '"isp":"[^"]+"' | cut -d'"' -f4 || true)
IS_HOSTING=$(echo "$IPAPI" | grep -oE '"hosting":(true|false)' | cut -d: -f2 || true)
IS_PROXY=$(echo "$IPAPI" | grep -oE '"proxy":(true|false)' | cut -d: -f2 || true)

IPV6=""
if [ -z "$PROXY" ] && [ "$IPV4_ONLY" -eq 0 ]; then
  IPV6=$(curl -6 -s --max-time 4 https://api6.ipify.org 2>/dev/null || true)
fi

echo "  IPv4 地址  : ${IPV4:-获取失败}"
echo "  归属地区   : ${COUNTRY:-?} / ${CITY:-?} (${TZ:-?})"
echo "  ASN / 组织 : ${ORG:-?}"
echo "  ISP 名称   : ${ISP_NAME:-?}"
echo "  ip-api标记 : 机房(hosting)=${IS_HOSTING:-?} | 代理(proxy)=${IS_PROXY:-?}"
if [ -n "$IPV6" ]; then
  echo -e "  IPv6 地址  : ${YELLOW}${IPV6}${RESET}"
elif [ -z "$PROXY" ] && [ "$IPV4_ONLY" -eq 0 ]; then
  echo -e "  IPv6 地址  : ${GREEN}无 (仅 IPv4)${RESET}"
fi

print_title "二、Google 真实地区 & 防送中专项检测 (核心)"
check_google_stack "-4" "IPv4" "$COUNTRY"
if [ -n "$IPV6" ]; then
  echo ""
  check_google_stack "-6" "IPv6" "$COUNTRY"
fi

YT_GL=$(curl -4 ${CURL_PROXY[@]+"${CURL_PROXY[@]}"} -s --max-time 8 -A "$UA" "https://www.youtube.com/" 2>/dev/null | grep -oE '"GL":"[A-Z]{2}"' | cut -d'"' -f4 | head -n 1 || true)
AISTUDIO_LOC=$(curl -4 ${CURL_PROXY[@]+"${CURL_PROXY[@]}"} -sI --max-time 8 -A "$UA" "https://aistudio.google.com/" 2>/dev/null | grep -i '^location:' | awk '{print $2}' | tr -d '\r' | head -n 1 || true)
AGY_CODE=$(curl -4 ${CURL_PROXY[@]+"${CURL_PROXY[@]}"} -s -o /dev/null -w "%{http_code}" --max-time 8 -A "$UA" "https://antigravity.google/" 2>/dev/null || true)

echo ""
echo "  YouTube 识别地区  : ${YT_GL:-获取失败}"
echo "  Antigravity 连通  : HTTP ${AGY_CODE:-超时}"
echo "  AI Studio 跳转    : ${AISTUDIO_LOC:-无跳转}"
if echo "$AISTUDIO_LOC" | grep -qiE 'available-regions|unsupported'; then
  echo -e "  AI Studio 状态    : ${RED}[受限] 跳转到了地区限制页${RESET}"
  FAIL_REASONS+=("Google AI Studio 地区受限")
else
  echo -e "  AI Studio 状态    : ${GREEN}[正常]${RESET}"
fi

print_title "三、主流 AI 平台实测 (OpenAI / Claude / Grok)"
OAI_API_CODE=$(curl -4 ${CURL_PROXY[@]+"${CURL_PROXY[@]}"} -s -o /dev/null -w "%{http_code}" --max-time 8 "https://api.openai.com/v1/models" 2>/dev/null || true)
GPT_LOC=$(curl -4 ${CURL_PROXY[@]+"${CURL_PROXY[@]}"} -s --max-time 6 "https://chatgpt.com/cdn-cgi/trace" 2>/dev/null | grep '^loc=' | cut -d= -f2 || true)
GPT_WEB_CODE=$(curl -4 ${CURL_PROXY[@]+"${CURL_PROXY[@]}"} -s -o /dev/null -w "%{http_code}" --max-time 8 -A "$UA" "https://chatgpt.com/" 2>/dev/null || true)

CLAUDE_API_CODE=$(curl -4 ${CURL_PROXY[@]+"${CURL_PROXY[@]}"} -s -o /dev/null -w "%{http_code}" --max-time 8 "https://api.anthropic.com/v1/messages" 2>/dev/null || true)
CLAUDE_LOC=$(curl -4 ${CURL_PROXY[@]+"${CURL_PROXY[@]}"} -s --max-time 6 "https://claude.ai/cdn-cgi/trace" 2>/dev/null | grep '^loc=' | cut -d= -f2 || true)
GROK_CODE=$(curl -4 ${CURL_PROXY[@]+"${CURL_PROXY[@]}"} -s -o /dev/null -w "%{http_code}" --max-time 8 -A "$UA" "https://grok.com/" 2>/dev/null || true)

if [ "$OAI_API_CODE" = "401" ]; then
  echo -e "  OpenAI API  : ${GREEN}[正常] HTTP 401 (接口可达，未封 IP/地区)${RESET}"
else
  echo -e "  OpenAI API  : ${RED}[异常] HTTP ${OAI_API_CODE:-超时} (403通常为地区/IP拦截)${RESET}"
  FAIL_REASONS+=("OpenAI API 异常 (HTTP ${OAI_API_CODE:-超时})")
fi
echo "  ChatGPT Web : HTTP ${GPT_WEB_CODE:-超时} | CF地区=${GPT_LOC:-?}"

if [ "$CLAUDE_API_CODE" = "405" ] || [ "$CLAUDE_API_CODE" = "401" ]; then
  echo -e "  Claude API  : ${GREEN}[正常] HTTP ${CLAUDE_API_CODE} (接口可达，CF地区=${CLAUDE_LOC:-?})${RESET}"
else
  echo -e "  Claude API  : ${RED}[异常] HTTP ${CLAUDE_API_CODE:-超时} (CF地区=${CLAUDE_LOC:-?})${RESET}"
  WARN_REASONS+=("Claude API 返回 HTTP ${CLAUDE_API_CODE:-超时}，可能存在地区或风控限制")
fi
echo "  Grok Web    : HTTP ${GROK_CODE:-超时}"

print_title "四、多库纯净度 + 400+黑名单 + 流媒体全套检测 (Check.Place)"
if [ "$FAST_MODE" -eq 1 ]; then
  echo -e "  ${YELLOW}已启用 --fast，跳过 Check.Place 全库扫描${RESET}"
else
  CP_ARGS=(-I)
  [ "$IPV4_ONLY" -eq 1 ] && CP_ARGS+=(-4)
  bash <(curl -sL https://Check.Place) "${CP_ARGS[@]}" ${CHECKPLACE_PROXY[@]+"${CHECKPLACE_PROXY[@]}"}
fi

print_title "五、最终新机验收结论"
if [ ${#FAIL_REASONS[@]} -eq 0 ]; then
  echo -e "  ${GREEN}${BOLD}>>> 综合判定：[通过] 未被 Google 送中，AI 核心服务正常，可以保留！${RESET}"
else
  echo -e "  ${RED}${BOLD}>>> 综合判定：[不通过] 建议换 IP 或 48 小时内退款！原因如下：${RESET}"
  for r in "${FAIL_REASONS[@]}"; do
    echo -e "      ${RED}- $r${RESET}"
  done
fi

if [ ${#WARN_REASONS[@]} -gt 0 ]; then
  echo -e "  ${YELLOW}>>> 额外提醒：${RESET}"
  for w in "${WARN_REASONS[@]}"; do
    echo -e "      ${YELLOW}- $w${RESET}"
  done
fi
echo ""
