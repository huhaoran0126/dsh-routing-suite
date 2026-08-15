#!/usr/bin/env bash
# 在 macOS 上从源码构建 dsh-super-injector（复用系统已装的 DSH 依赖，无需源码 checkout）
# 用法：bash scripts/build-injector-macos.sh   （仓库根目录执行；产物在 injector/lib/）
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT/injector"

command -v npm >/dev/null || { echo "✗ 需要 npm"; exit 1; }
command -v node >/dev/null || { echo "✗ 需要 node"; exit 1; }

# 定位全局安装的 DSH（npm root -g 下的 @deepseek-ai/dsh）
GLOBAL_ROOT="$(npm root -g 2>/dev/null || true)"
if [ -z "$GLOBAL_ROOT" ] || [ ! -d "$GLOBAL_ROOT/@deepseek-ai/dsh" ]; then
  echo "✗ 找不到全局 DSH 安装（npm root -g 下需存在 @deepseek-ai/dsh）"
  echo "  可先：npm ls -g --depth=0 | grep dsh，或设置 DSH_NODE_MODULES=<dsh/node_modules 路径>"
  exit 1
fi
G="${DSH_NODE_MODULES:-$GLOBAL_ROOT/@deepseek-ai/dsh/node_modules}"
[ -d "$G" ] || { echo "✗ DSH node_modules 不存在：$G"; exit 1; }

# 用本仓库自己的 npm 缓存，绕开全局缓存权限问题
export npm_config_cache="$PWD/.npm-cache"

# 1) 安装 devDeps（tsdown/typescript）；跳过 peer 自动安装（@deepseek-ai/dsh-type-meta 等 peer 未发布到 npm，但注入器不 import 它们）
echo "=== npm install (devDeps, legacy-peer-deps) ==="
npm install --legacy-peer-deps --no-audit --no-fund 2>&1 | tail -4

# 2) 链接运行时依赖到本仓库 node_modules（等价上游 build.sh 从 DSH checkout 链接，这里指到全局已装实例）
echo "=== linking runtime deps from $G ==="
mkdir -p node_modules/@deepseek-ai node_modules/@standard-schema
ln -sfn "$G/@deepseek-ai/cordis" node_modules/cordis
ln -sfn "$G/@deepseek-ai/dsh-tools" node_modules/@deepseek-ai/dsh-tools
ln -sfn "$G/@deepseek-ai/schemastery" node_modules/schemastery
ln -sfn "$G/@standard-schema/spec" node_modules/@standard-schema/spec
ln -sfn "$G/@deepseek-ai/dsh-client-ui-slots" node_modules/@deepseek-ai/dsh-client-ui-slots
ln -sfn "$G/@deepseek-ai/dsh-client-runtime" node_modules/@deepseek-ai/dsh-client-runtime

# 3) tsdown 双 bundle（host 自包含 + client）
echo "=== tsdown ==="
./node_modules/.bin/tsdown
echo "=== 产物 ==="
ls -la lib/
echo "构建完成：injector/lib/index.js（自包含 ESM）+ lib/client.js（浏览器端）"
