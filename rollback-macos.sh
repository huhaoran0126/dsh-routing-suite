#!/usr/bin/env bash
# dsh-routing-suite — macOS 回滚脚本：清除注入器与预设，恢复未装状态
# 用法：bash rollback-macos.sh [--dry-run]
set -u
ROOT="$(cd "$(dirname "$0")" && pwd)"
DRY="${1:-}"
DSH_HOME="${DSH_HOME:-$HOME/.dsh}"
STABLE="$DSH_HOME/external/dsh-super-injector"
LINK="$DSH_HOME/profiles/web/node_modules/@yjh051108/dsh-super-injector"
PATCH="$DSH_HOME/profiles/web/cordis.patch.yml"
PRESET_TARGET="$DSH_HOME/.agent-presets/router-standard"
REGISTRY="$DSH_HOME/super-injector"

say()  { printf '\033[1;34m%s\033[0m\n' "▶ $*"; }
info(){ printf '\033[0;36m  %s\033[0m\n' "$*"; }

say "回滚清单"
##### 1) 预设 #####
if [ -d "$PRESET_TARGET" ]; then rm -rf "$PRESET_TARGET" && echo "  ✓ 已删预设 $PRESET_TARGET"; else echo "  · 预设不存在（跳过）"; fi
##### 2) 注入清单与运行时数据 #####
if [ -e "$REGISTRY" ]; then rm -rf "$REGISTRY" && echo "  ✓ 已删运行时数据 $REGISTRY（registry.json）"; else echo "  · 无运行时数据（跳过）"; fi
##### 3) profile node_modules 链接 #####
if [ -L "$LINK" ] || [ -e "$LINK" ]; then rm -rf "$LINK" && echo "  ✓ 已删链接 $LINK"; else echo "  · 无链接（跳过）"; fi
##### 4) 插件稳定落点 #####
if [ -d "$STABLE" ]; then rm -rf "$STABLE" && echo "  ✓ 已删插件本体 $STABLE"; else echo "  · 插件本体不存在（跳过）"; fi
##### 5) patch 恢复：优先从备份恢复，否则去掉注入器条目 #####
if [ -f "$PATCH.pre-injector.bak" ]; then
  cp "$PATCH.pre-injector.bak" "$PATCH" && echo "  ✓ 已用 $PATCH.pre-injector.bak 恢复 patch"
else
  if grep -q dsh-super-injector "$PATCH" 2>/dev/null; then
    echo "  → 无备份，手工清理 patch（见说明）"
  else
    echo "  · patch 本来就没有注入器条目（跳过）"
  fi
fi

say "完成"
echo "重启 dsh web 后：dev_* 工具消失、预设列表不含 Router Standard，即回滚完成。"
echo "若之前装过 pnpm（本方案未用），补一句：npm rm -g pnpm"
