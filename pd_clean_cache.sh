#!/bin/bash
# Parallels Desktop 更新提示缓存清理脚本
# 修正记录 (2026-12-01):
#   - prl_disp_service 是 root 进程, pkill 需要 sudo
#   - ProductUpdate key 中的分隔符是 U+00B7 中点(·), 不是全角句点(．), 且版本号随 PD 版本变化
#   - defaults delete 对带空格域名不稳定, 改用 PlistBuddy 直接编辑 plist
#   - 编辑后需刷新 cfprefsd, 否则缓存会写回旧值
set -e

DOMAIN="com.parallels.Parallels Desktop"
PLIST="$HOME/Library/Preferences/com.parallels.Parallels Desktop.plist"

# 1. 退出 Parallels 并确认进程结束 (prl_disp_service 为 root 进程, 必须 sudo)
echo "[1/4] 退出 Parallels 进程..."
pkill -f prl_client_app 2>/dev/null || true
sudo pkill -9 prl_disp_service 2>/dev/null || true
sleep 2
if pgrep -f "prl_client_app|prl_disp_service" >/dev/null; then
    echo "  警告: 仍有 Parallels 进程存活, 请手动退出后重试"; exit 1
fi
echo "  进程已全部退出"

# 2. 动态删除缓存的更新标记与元数据 (key 含 U+00B7 中点, 版本号不硬编码)
echo "[2/4] 清理更新缓存标记..."
defaults write "$DOMAIN" "ProductUpdate.MinorUpdate.DownloadUrl" ""
defaults write "$DOMAIN" "ProductUpdate.MinorUpdate.UpdatePromoUrl" ""
defaults write "$DOMAIN" "ProductUpdate.MinorUpdate.TransactionId" ""
# UpdateAvailable 的 key 形如 "ProductUpdate.UpdateAvailable.20·4·1-55996", 动态提取
KEYS=$(grep -o 'ProductUpdate\.UpdateAvailable\.[^<]*' "$PLIST" 2>/dev/null | sort -u || true)
FOUND=0
for KEY in $KEYS; do
    # PlistBuddy 路径需转义中点以外的特殊字符; 中点(U+00B7)可安全用于路径
    if /usr/libexec/PlistBuddy -c "Delete :'${KEY}'" "$PLIST" 2>/dev/null; then
        echo "  已删除: $KEY"; FOUND=1
    fi
done
[ "$FOUND" = "0" ] && echo "  未发现 UpdateAvailable 缓存标记 (可能已清理过)"

# 3. 关闭自动检查更新 (0=从不)
echo "[3/4] 关闭检查更新..."
defaults write "$DOMAIN" "Application preferences.Check for updates" -int 0

# 4. 刷新 cfprefsd 防止缓存写回
echo "[4/4] 刷新偏好缓存..."
killall -u "$(whoami)" cfprefsd 2>/dev/null || true

echo ""
echo "=== 清理完成, 验证结果 ==="
defaults read "$DOMAIN" 2>/dev/null | grep -iE "ProductUpdate|Check for updates" || echo "(无 ProductUpdate 缓存残留)"
echo ""
echo "现在可以重新打开 Parallels Desktop"
