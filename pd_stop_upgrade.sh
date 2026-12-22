#!/bin/bash
# =============================================================================
# pd_stop_upgrade.sh — Parallels Desktop 管控工具 (hosts 屏蔽 + 更新缓存清理)
# =============================================================================
#
# 用法:
#   sudo ./pd_stop_upgrade.sh              不带参数默认执行 all (清缓存 + 装 hosts 屏蔽)
#   sudo ./pd_stop_upgrade.sh hosts install     安装/刷新 hosts 屏蔽区域 (幂等, 先移除旧区域)
#   sudo ./pd_stop_upgrade.sh hosts uninstall   一键清理 hosts 屏蔽区域
#   sudo ./pd_stop_upgrade.sh clean             清理更新弹窗缓存 (需先退出 Parallels)
#   sudo ./pd_stop_upgrade.sh all               clean + hosts install 一键完整管控
#   ./pd_stop_upgrade.sh status                 查看 hosts 屏蔽与更新缓存状态
# 测试:  HOSTS_FILE=/tmp/test_hosts ./pd_stop_upgrade.sh hosts install  (免 sudo)
#
# 权限说明: hosts 修改需 root; 偏好设置(defaults/plist)必须以真实用户身份写入,
#           因此 root 执行时自动通过 sudo -u $SUDO_USER 降权操作偏好
# =============================================================================
set -euo pipefail

# ---------------- 通用变量 ----------------
REAL_USER="${SUDO_USER:-$(whoami)}"
REAL_HOME=$(eval echo "~$REAL_USER")
HOSTS_FILE="${HOSTS_FILE:-/etc/hosts}"
LOCKED_BEFORE=0

# 以真实用户身份执行命令 (root 下降权, 避免 defaults 写入 root 偏好域)
as_user() {
    if [ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ]; then
        sudo -u "$SUDO_USER" "$@"
    else
        "$@"
    fi
}

# ---------------- hosts 屏蔽清单 (Parallels Desktop, 2026-11-23) ----------------
BLOCK_CONTENT=$(cat <<'PD_BLOCK_EOF'
# ==============================================================================
# App: Parallels Desktop (虚拟机)
# 目标: 阻断 激活校验 / 更新 / 许可心跳 / 遥测上报 / 商城 网络访问
# 整理日期: 2026-11-23

# --- 1. 主域与区域门户站 ---
127.0.0.1 parallels.com
127.0.0.1 parallels.cn
127.0.0.1 parallels.de
127.0.0.1 parallels.es
127.0.0.1 parallels.fr
127.0.0.1 parallels.it
127.0.0.1 parallels.jp
127.0.0.1 parallels.kr
127.0.0.1 parallels.nl
127.0.0.1 parallels.pl
127.0.0.1 parallels.pt
127.0.0.1 parallels.ru
127.0.0.1 parallels.tw
127.0.0.1 parallels.hk
127.0.0.1 parallels.com.au
127.0.0.1 parallels.com.br
127.0.0.1 parallels.co.uk
127.0.0.1 parallels.com.tr
127.0.0.1 parallelskorea.com
127.0.0.1 myparallels.com

# --- 2. www 各区域站点 ---
127.0.0.1 www.parallels.com
127.0.0.1 www.parallels.cn
127.0.0.1 www.parallels.de
127.0.0.1 www.parallels.es
127.0.0.1 www.parallels.fr
127.0.0.1 www.parallels.it
127.0.0.1 www.parallels.jp
127.0.0.1 www.parallels.kr
127.0.0.1 www.parallels.nl
127.0.0.1 www.parallels.pl
127.0.0.1 www.parallels.pt
127.0.0.1 www.parallels.ru
127.0.0.1 www.parallels.tw
127.0.0.1 www.parallels.hk
127.0.0.1 www.parallels.com.au
127.0.0.1 www.parallels.com.br
127.0.0.1 www.parallels.co.uk
127.0.0.1 www.parallels.com.tr
127.0.0.1 www.parallelskorea.com
127.0.0.1 www.myparallels.com

# --- 3. 官方 KB128971 通信主机（国际 + 中国区） ---
# Licensing（许可心跳/校验）
127.0.0.1 desktop.parallels.com
127.0.0.1 desktop.parallels.cn
# Activation（激活）
127.0.0.1 license.parallels.com
127.0.0.1 license.parallels.cn
# Account management（账号登陆/SSO）
127.0.0.1 account.parallels.com
127.0.0.1 account.parallels.cn
# My Account 门户（KB130008 点名入口 https://my.parallels.com）
127.0.0.1 my.parallels.com
127.0.0.1 my.parallels.cn
# Technical data reports（技术数据上报 = 遥测）
127.0.0.1 reportus.parallels.com
127.0.0.1 reportus.parallels.cn
# Sending feedback（反馈/崩溃报告）
127.0.0.1 support.parallels.com
127.0.0.1 support.parallels.cn
# 企业版管理 API
127.0.0.1 pda-api.parallels.com
127.0.0.1 pda-api.parallels.cn

# --- 4. 下载 / 更新通道 ---
127.0.0.1 download.parallels.com
127.0.0.1 download.parallels.cn
127.0.0.1 downloads.parallels.com
127.0.0.1 downloads.parallels.cn
127.0.0.1 update.parallels.com
127.0.0.1 update.parallels.cn
127.0.0.1 version.parallels.com
127.0.0.1 version.parallels.cn

# --- 5. CDN 回退别名（download/update/desktop/reportus 的 cloudflare CNAME） ---
127.0.0.1 download.parallels.com.cdn.cloudflare.net
127.0.0.1 download.parallels.cn.cdn.cloudflare.net
127.0.0.1 update.parallels.com.cdn.cloudflare.net
127.0.0.1 update.parallels.cn.cdn.cloudflare.net
127.0.0.1 desktop.parallels.com.cdn.cloudflare.net
127.0.0.1 desktop.parallels.cn.cdn.cloudflare.net
127.0.0.1 reportus.parallels.com.cdn.cloudflare.net
127.0.0.1 static.parallels.com.cdn.cloudflare.net
127.0.0.1 parallels.com.cdn.cloudflare.net

# --- 6. 激活/许可校验网关（黑名单 blist / VoIP 授权 / 老版本网关） ---
127.0.0.1 pdfm.blist.parallels.com
127.0.0.1 pdfm.vl.parallels.com
127.0.0.1 pdfm7.blist.parallels.com
127.0.0.1 pdfm7.vl.parallels.com
127.0.0.1 pd6.blist.parallels.com
127.0.0.1 pd7.blist.parallels.com
127.0.0.1 pd8.blist.parallels.com
127.0.0.1 registration.parallels.com
127.0.0.1 registration.parallels.cn
127.0.0.1 activation.parallels.com
127.0.0.1 activation.parallels.cn
127.0.0.1 licensing.parallels.com
127.0.0.1 licensing.parallels.cn
127.0.0.1 gk.parallels.com
127.0.0.1 gk86.parallels.com
127.0.0.1 pax01.parallels.com
127.0.0.1 pax-manager.myparallels.com
127.0.0.1 pax.parallels.com
127.0.0.1 tlnvas400.parallels.com

# --- 7. 遥测 / 上报 / 追踪 ---
127.0.0.1 reports.parallels.com
127.0.0.1 report.parallels.com
127.0.0.1 tracking.parallels.com
127.0.0.1 telemetry.parallels.com
127.0.0.1 metrics.parallels.com
127.0.0.1 feedback.parallels.com
127.0.0.1 survey.parallels.com
127.0.0.1 eng.parallels.com

# --- 8. 商城 / 营销 / 推广 ---
127.0.0.1 buy.parallels.com
127.0.0.1 shop.parallels.com
127.0.0.1 store.parallels.com
127.0.0.1 preorders.parallels.com
127.0.0.1 marketing.parallels.com
127.0.0.1 info.parallels.com
127.0.0.1 go.parallels.com
127.0.0.1 links.parallels.com
127.0.0.1 click.parallels.com
127.0.0.1 email.parallels.com
127.0.0.1 buttons.parallels.com
127.0.0.1 pdfm.parallels.com

# --- 9. 静态资源 / API / 边缘节点 ---
127.0.0.1 static.parallels.com
127.0.0.1 static.parallels.cn
127.0.0.1 cdn.parallels.com
127.0.0.1 images.parallels.com
127.0.0.1 api.parallels.com
127.0.0.1 sdk.parallels.com
127.0.0.1 aurora.parallels.com
127.0.0.1 tor.parallels.com
127.0.0.1 link.parallels.com

# --- 10. 帮助 / 文档 / 社区 / 状态页 ---
127.0.0.1 kb.parallels.com
127.0.0.1 docs.parallels.com
127.0.0.1 forum.parallels.com
127.0.0.1 status.parallels.com
127.0.0.1 blog.parallels.com

# --- 11. 内部/边缘域（应用内出现 forum-staging.prls.net） ---
127.0.0.1 prls.net
127.0.0.1 forum-staging.prls.net
127.0.0.1 www.prls.net

# --- 12. 付费链路（按需解注释） ---
127.0.0.1 parallels-s.cleverbridge.com
127.0.0.1 cleverbridge.com
PD_BLOCK_EOF
)

MARK_BEGIN="# >>> PD-BLOCK BEGIN (managed by pd_stop_upgrade.sh) >>>"
MARK_END="# <<< PD-BLOCK END <<<"

# =============================================================================
# hosts 屏蔽模块
# =============================================================================

need_root() {
    if [ "$(id -u)" -ne 0 ] && [ "$HOSTS_FILE" = "/etc/hosts" ]; then
        exec sudo HOSTS_FILE="$HOSTS_FILE" /bin/bash "$0" "$@"
    fi
}

unlock_hosts() {
    local flags
    flags=$(stat -f '%Sf' "$HOSTS_FILE" 2>/dev/null || echo "")
    case "$flags" in
        *uchg*|*schg*)
            chflags nouchg,noschg "$HOSTS_FILE"
            LOCKED_BEFORE=1
            echo "  已临时解除 hosts 文件锁定 (uchg/schg)"
            ;;
    esac
}

relock_hosts() {
    if [ "$LOCKED_BEFORE" -eq 1 ]; then
        chflags uchg,schg "$HOSTS_FILE"
        echo "  已恢复 hosts 文件锁定"
    fi
}

remove_block() {
    if grep -qF "$MARK_BEGIN" "$HOSTS_FILE" 2>/dev/null; then
        local tmp
        tmp=$(mktemp)
        awk -v b="$MARK_BEGIN" -v e="$MARK_END" '
            $0 == b { inblock = 1; next }
            $0 == e { inblock = 0; next }
            !inblock { print }
        ' "$HOSTS_FILE" | perl -0pe 's/\n+\z/\n/' > "$tmp"
        cat "$tmp" > "$HOSTS_FILE"
        rm -f "$tmp"
        echo "  已移除旧托管区域"
    fi
}

# 去重: 移除托管区域之外散落的旧版手动 Parallels 屏蔽行
dedupe_unmanaged() {
    local tmp removed
    tmp=$(mktemp)
    removed=$(grep -Ec '^[[:space:]]*127\.0\.0\.1[[:space:]]+([^[:space:]]*parallels[^[:space:]]*|[^[:space:]]*prls\.net)[[:space:]]*$' "$HOSTS_FILE" 2>/dev/null) || removed=0
    if [ "$removed" -gt 0 ]; then
        grep -Ev '^[[:space:]]*127\.0\.0\.1[[:space:]]+([^[:space:]]*parallels[^[:space:]]*|[^[:space:]]*prls\.net)[[:space:]]*$' "$HOSTS_FILE" \
            | perl -0pe 's/\n+\z/\n/' > "$tmp"
        cat "$tmp" > "$HOSTS_FILE"
        echo "  已去重 $removed 条散落的旧版手动 Parallels 屏蔽行"
    fi
    rm -f "$tmp"
}

flush_dns() {
    if [ "$HOSTS_FILE" = "/etc/hosts" ] && [ "$(id -u)" -eq 0 ]; then
        dscacheutil -flushcache
        killall -HUP mDNSResponder 2>/dev/null || true
        echo "  已刷新 DNS 缓存"
    fi
}

cmd_hosts_install() {
    need_root
    [ -f "$HOSTS_FILE" ] || touch "$HOSTS_FILE"
    echo "[hosts/install] 目标: $HOSTS_FILE"
    unlock_hosts
    remove_block
    dedupe_unmanaged
    {
        echo ""
        echo "$MARK_BEGIN"
        echo "$BLOCK_CONTENT"
        echo "$MARK_END"
    } >> "$HOSTS_FILE"
    local count
    count=$(grep -cE '^127\.0\.0\.1' <<< "$BLOCK_CONTENT")
    echo "  已写入托管区域: $count 条屏蔽记录"
    relock_hosts
    flush_dns
    echo "[hosts/install] 完成"
}

cmd_hosts_uninstall() {
    need_root
    echo "[hosts/uninstall] 目标: $HOSTS_FILE"
    unlock_hosts
    remove_block
    relock_hosts
    flush_dns
    echo "[hosts/uninstall] 完成, 屏蔽区域已全部清理"
}

# =============================================================================
# 更新缓存清理模块 (阻断"有新版本"弹窗的本地缓存根源)
# =============================================================================

PD_DOMAIN="com.parallels.Parallels Desktop"

cmd_clean() {
    echo "[clean] 目标: $PD_DOMAIN (用户: $REAL_USER)"

    # 1. 退出 Parallels 进程 (prl_disp_service 为 root 进程, 必须 sudo)
    echo "  [1/4] 退出 Parallels 进程..."
    pkill -f prl_client_app 2>/dev/null || true
    sudo pkill -9 prl_disp_service 2>/dev/null || true
    sleep 2
    if pgrep -f "prl_client_app|prl_disp_service" >/dev/null; then
        echo "  错误: 仍有 Parallels 进程存活, 请手动退出后重试"; exit 1
    fi
    echo "        进程已全部退出"

    # 2. 清空下载元数据 + 动态删除 UpdateAvailable 标记
    #    macOS 14 上 cfprefsd 写出的偏好为二进制 plist, 直接 grep 原文件不可靠,
    #    改用 defaults read 枚举 ProductUpdate.* 键 (key 含空格/版本号, 逐行处理)
    echo "  [2/5] 清理更新缓存标记..."
    local keys found=0 key
    keys=$(as_user defaults read "$PD_DOMAIN" 2>/dev/null \
        | grep -oE '"ProductUpdate\.[^"]+"' | tr -d '"' | sort -u) || true
    while IFS= read -r key; do
        [ -z "$key" ] && continue
        if as_user defaults delete "$PD_DOMAIN" "$key" 2>/dev/null; then
            echo "        已删除: $key"; found=1
        fi
    done <<< "$keys"
    [ "$found" -eq 0 ] && echo "        未发现 ProductUpdate.* 缓存标记 (可能已清理过)"

    # 3. 清理已下载的更新安装包缓存 (阻断"已就绪/安装更新"类弹窗)
    echo "  [3/5] 清理更新安装包缓存..."
    local cachedir
    for cachedir in "$REAL_HOME/Library/Parallels/Updates" "$REAL_HOME/Library/Parallels/Upgrades"; do
        if [ -d "$cachedir" ] && [ -n "$(ls -A "$cachedir" 2>/dev/null)" ]; then
            rm -rf "${cachedir:?}/"*
            echo "        已清空: $cachedir"
        fi
    done

    # 4. 关闭自动检查更新 (0=从不)
    echo "  [4/5] 关闭检查更新..."
    as_user defaults write "$PD_DOMAIN" "Application preferences.Check for updates" -int 0

    # 5. 刷新 cfprefsd 防止缓存写回
    echo "  [5/5] 刷新偏好缓存..."
    killall -u "$REAL_USER" cfprefsd 2>/dev/null || true

    echo "[clean] 完成"
}

# =============================================================================
# 状态查看
# =============================================================================

cmd_status() {
    echo "=== [hosts] 文件: $HOSTS_FILE ==="
    if grep -qF "$MARK_BEGIN" "$HOSTS_FILE" 2>/dev/null; then
        local count
        count=$(awk -v b="$MARK_BEGIN" -v e="$MARK_END" '
            $0 == b { inb = 1; next }
            $0 == e { inb = 0 }
            inb && /^127\.0\.0\.1/ { n++ }
            END { print n + 0 }
        ' "$HOSTS_FILE")
        echo "  托管区域: 存在 ($count 条屏蔽记录)"
        local flags
        flags=$(stat -f '%Sf' "$HOSTS_FILE" 2>/dev/null || echo "")
        case "$flags" in
            *uchg*|*schg*) echo "  文件锁定: 是 (防 Parallels 改写)" ;;
            *)             echo "  文件锁定: 否" ;;
        esac
    else
        echo "  托管区域: 不存在"
    fi
    if [ "$HOSTS_FILE" = "/etc/hosts" ]; then
        for d in update.parallels.com download.parallels.com; do
            echo "  DNS抽查 $d -> $(dscacheutil -q host -a name "$d" 2>/dev/null | grep ip_address | head -1 | awk '{print $2}')"
        done
    fi

    echo ""
    echo "=== [缓存] 偏好域: $PD_DOMAIN ==="
    as_user defaults read "$PD_DOMAIN" 2>/dev/null | grep -iE "UpdateAvailable|DownloadUrl|Check for updates" \
        | sed 's/^/  /' || echo "  (无更新缓存残留)"
}

# =============================================================================
# 入口
# =============================================================================
usage() {
    sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
    exit 1
}

case "${1:-all}" in
    hosts)
        case "${2:-}" in
            install)   cmd_hosts_install ;;
            uninstall) cmd_hosts_uninstall ;;
            *) usage ;;
        esac
        ;;
    clean)  cmd_clean ;;
    all)
        need_root
        cmd_clean
        cmd_hosts_install
        ;;
    status) cmd_status ;;
    *)      usage ;;
esac
