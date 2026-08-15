#!/usr/bin/env bash
# dsh-routing-suite — macOS 手动装配（免 pnpm / 免 GitHub Release CDN）
# 用法：bash deploy-macos.sh [--dry-run]
set -u
ROOT="$(cd "$(dirname "$0")" && pwd)"
DRY="${1:-}"
DSH_HOME="${DSH_HOME:-$HOME/.dsh}"
PLUGIN_NAME='@yjh051108/dsh-super-injector'
SRC="$ROOT/injector"
STABLE="$DSH_HOME/external/dsh-super-injector"
LINK="$DSH_HOME/profiles/web/node_modules/$PLUGIN_NAME"
PATCH="$DSH_HOME/profiles/web/cordis.patch.yml"
PRESET_TARGET="$DSH_HOME/.agent-presets/router-standard"

say()  { printf '\033[1;34m%s\033[0m\n' "▶ $*"; }
info(){ printf '\033[0;36m  %s\033[0m\n' "$*"; }
run() {
  if [ "$DRY" = "--dry-run" ]; then info "[dry-run] $*"; return 0; fi
  info "$*"; "$@"
}

say "环境核对"
command -v dsh >/dev/null || { echo "✗ 找不到 dsh CLI"; exit 1; }
[ -f "$SRC/lib/index.js" ] || { echo "✗ 注入器未构建：$SRC/lib/index.js"; exit 1; }
[ -f "$SRC/cordis.patch.yml" ] || { echo "✗ 注入器目录不完整"; exit 1; }
[ -f "$ROOT/preset/preset/agent.cordis.yml" ] || { echo "✗ preset 源码缺失"; exit 1; }
[ -d "$DSH_HOME/profiles/web" ] || { echo "✗ 未找到 web profile"; exit 1; }
[ "$DRY" = "--dry-run" ] && say "DRY-RUN 模式（只打印不执行）"

say "[1/4] 复制注入器产物"
if [ -d "$STABLE" ]; then
  info "已存在，跳过覆盖（如需重装先 rollback）"
else
  run mkdir -p "$STABLE"
  run cp -R "$SRC/lib" "$STABLE/lib"
  run cp "$SRC/cordis.patch.yml" "$SRC/package.json" "$STABLE/"
  run cp -R "$SRC/scripts" "$STABLE/scripts"
  run cp "$SRC/README.md" "$SRC/INSTALL.md" "$SRC/CHANGELOG.md" "$STABLE/"
  if [ "$DRY" = "--dry-run" ]; then info "产物：$(ls "$SRC/lib" | tr "\n" " ")" ; fi
fi
[ "$DRY" != "--dry-run" ] && { [ -f "$STABLE/lib/index.js" ] || { echo "✗ 稳定落点无 lib/index.js"; exit 1; }; }

say "[2/4] patch 装配（cordis.patch.yml 注入 loader entry）"
if grep -q dsh-super-injector "$PATCH" 2>/dev/null; then
  info "patch 已含注入器条目，跳过写入"
else
  run cp "$PATCH" "$PATCH.pre-injector.bak"
  if [ "$DRY" = "--dry-run" ]; then
    info "[dry-run] 写入 patch：- insert: dsh-super-injector"
  else
    python3 - "$PATCH" <<'PY'
import sys
p = sys.argv[1]
new = "- insert:\n    - id: dsh-super-injector\n      name: '@yjh051108/dsh-super-injector'\n      config: {}\n"
with open(p, 'w', encoding='utf-8') as f: f.write(new)
print('  → 注入器条目已写入 ' + p)
PY
  fi
fi
run mkdir -p "$(dirname "$LINK")"
if [ -e "$LINK" ]; then info "链接已存在"; else run ln -s "$STABLE" "$LINK"; fi

say "[3/4] 安装 router-standard 预设"
if [ -d "$PRESET_TARGET" ]; then info "预设已存在，跳过"; else
  run mkdir -p "$DSH_HOME/.agent-presets"
  run cp -R "$ROOT/preset/preset" "$PRESET_TARGET"
  if [ "$DRY" = "--dry-run" ]; then info "$(ls "$ROOT/preset/preset" | tr "\n" " ")" ; fi
fi

say "[4/4] 完成 — 需重启 DSH web"
info "1) 在启动 dsh 的终端 Ctrl-C 停掉 dsh web（PID 用 lsof -nP -iTCP:3080 查）"
info "2) 重新运行 dsh web"
info "3) 新建会话 → 预设列表应出现 Router Standard (experimental)"
info "4) 对 agent 说 dev_plugin_status → 应见 dsh-super-injector active；说 dev_self_test → 8/8 PASS"
echo
echo "部署完成。回滚：bash rollback-macos.sh"