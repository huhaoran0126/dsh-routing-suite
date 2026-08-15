# dsh-routing-suite — macOS 部署与回滚方案

> 目标机器：macOS（本机 DSH **0.1.0-rc.6**，DSH_HOME=/Users/alanhu/.dsh，web profile 运行于 127.0.0.1:3080）
> 适用对象：把 **dsh-super-injector（v0.3.3）+ router-standard 预设（v0.1.1）** 装进 DSH web 的完整流程。
> 配套脚本：`deploy-macos.sh`（部署）、`rollback-macos.sh`（回滚）、`build-injector-macos.sh`（构建）。

---

## 一、总体思路

套装里两个组件的安装方式不同：

| 组件 | 安装方式 | 落点 |
|---|---|---|
| **注入器**（运行时手术台） | 本地构建 → 手动装配（patch + 软链，免 pnpm） | `~/.dsh/external/dsh-super-injector` + profile patch |
| **路由预设**（思维模式路由） | 目录复制 | `~/.dsh/.agent-presets/router-standard` |

> 为什么不用官方 `dsh plugin --profile web add`？本机三个现实障碍，见下节。

## 二、环境前提核实（已逐项验证）

| # | 障碍 | 实测结论 | 对策 |
|---|---|---|---|
| 1 | `dsh plugin` 子命令需要 **pnpm** | 本机 PATH 无 pnpm，命令直接报错 | 手动装配（patch + `ln -s`），不装 pnpm |
| 2 | GitHub **Release CDN** 下载超时 | api.github.com 可用、git 克隆可用、**npm registry 可用**；但 release 资产主机 objects.githubusercontent.com 超时 | 从源码本地构建注入器（tsdown 打成自包含 lib/index.js，与官方 tgz 等价） |
| 3 | **重启 = 当前会话掉线** | 本机 GUI 即 `node dsh web` 进程（PID 见 `lsof -nP -iTCP:3080`） | 重启步骤由用户在终端执行 |

兼容性：DSH 0.1.0-rc.6 正是注入器 SPEC 文档标注的目标源码版本；预设发现机制（`$DSH_HOME/.agent-presets/<id>`，id 须匹配 `^[a-z0-9][a-z0-9-]*$`，组成文件 `agent.cordis.yml`）已对照 dsh-agent-presets 源码核实，router-standard 全部满足。

## 三、部署方案（三步）

### 第 0 步：构建注入器（已在本仓库完成，产物在 injector/lib/）

```bash
bash build-injector-macos.sh
# 产物：injector/lib/index.js（自包含 ESM，仅依赖 node:*）+ injector/lib/client.js（浏览器端）
```

构建要点（脚本已封装）：
1. `npm install --legacy-peer-deps` 只装 devDeps（`@deepseek-ai/dsh-type-meta` 等 peer 包未发布，但不被 import，跳过即可）；
2. 用**本仓库自己的 npm 缓存**（`.npm-cache`），绕开全局缓存被 root 占用的问题；
3. 把 `@deepseek-ai/cordis / dsh-tools / schemastery / @standard-schema/spec / dsh-client-*` 从**全局 DSH 的 node_modules** 软链过来（等价上游 build.sh 从源码 checkout 链接）；
4. `tsdown` 生成 host + client 双 bundle。

### 第 1 步：部署（不用 pnpm、不用下载 Release）

```bash
bash deploy-macos.sh          # 实际执行（先 bash deploy-macos.sh --dry-run 预览）
```

脚本做四件事：

1. **复制注入器产物到稳定落点** `~/.dsh/external/dsh-super-injector`（lib/、cordis.patch.yml、package.json、scripts/、文档）— 解耦工作区位置，删工作区不影响已装实例；
2. **patch 装配**：备份 `~/.dsh/profiles/web/cordis.patch.yml` → `.pre-injector.bak`，写入 loader entry：

```yaml
- insert:
    - id: dsh-super-injector
      name: '@yjh051108/dsh-super-injector'
      config: {}
```

并建软链：`ln -s ~/.dsh/external/dsh-super-injector ~/.dsh/profiles/web/node_modules/@yjh051108/dsh-super-injector`
3. **装预设**：`cp -R preset/preset ~/.dsh/.agent-presets/router-standard`；
4. **提示重启**。

### 第 2 步：重启 DSH web（关键一步，会中断当前会话）

```bash
# 在启动 dsh 的终端里 Ctrl-C 停掉 dsh web，然后：
dsh web
```

或一条命令：`kill $(lsof -tiTCP:3080 -sTCP:LISTEN)` 后再 `dsh web`。

### 第 3 步：验证

1. GUI 新建会话 → 预设列表应出现 **Router Standard (experimental)**；
2. 对 agent 说 `dev_plugin_status` → 应见 `dsh-super-injector` active，操作统计面板正常；
3. 说 `dev_self_test` → 期望 **8/8 PASS**；
4. 正常发任务：生成类任务自动 react、修复类自动 spec、模糊任务进 weak 内路由；可用 `dev_router_status` / `dev_router_mode` 查看和调模式。

## 四、使用

- **路由预设**：新建会话选 Router Standard (experimental)，直接发任务即可，其余自动。
- **注入器**：对 agent 一句话——
  - `dev_plugin_status` / `dev_self_test`：状态与自检
  - `dev_inject_plugin {"dir": "<插件包绝对路径>"}`：运行时注入（免重启即生效）
  - `dev_uninject_plugin`：卸载注入模组
  - 改代码 → build → 约 1.5 秒自动重载（或 `dev_reload_package`）
  - `dev_install_package`：热装配，重启后由官方 bundles 接管
  - `dev_clear_routes`：路由残留自愈

## 五、回滚方案

### 一键回滚

```bash
bash rollback-macos.sh
```

脚本依次清理并打印每步结果：
1. 删预设 `~/.dsh/.agent-presets/router-standard`
2. 删运行时数据 `~/.dsh/super-injector/`（registry.json 等，重启自愈用）
3. 删 profile 软链 `~/.dsh/profiles/web/node_modules/@yjh051108/dsh-super-injector`
4. 删插件本体 `~/.dsh/external/dsh-super-injector`
5. patch：有 `.pre-injector.bak` 直接还原；没有则手工去掉 `- insert: dsh-super-injector` 段

### 手动回滚（同上 5 项逐条执行）

```bash
D=~/.dsh
rm -rf "$D/.agent-presets/router-standard"
rm -rf "$D/super-injector"
rm -rf "$D/profiles/web/node_modules/@yjh051108"
rm -rf "$D/external/dsh-super-injector"
cp "$D/profiles/web/cordis.patch.yml.pre-injector.bak" "$D/profiles/web/cordis.patch.yml"  # 或手工恢复
```

### 回滚后验证

重启 `dsh web` 后确认：`dev_*` 工具消失、预设列表不含 Router Standard、会话回到标准行为。

> 本方案未装 pnpm、未改 bundle 列表，**不需要** `dsh plugin --profile web remove`。若以后改走官方路径（装 pnpm / `dsh plugin add`），回滚时补：`dsh plugin --profile web remove @yjh051108/dsh-super-injector` 并处理 `~/.dsh/profiles/web/package.json` 的 bundles 项。

## 六、常见问题排错

| 症状 | 处理 |
|---|---|
| deploy-macos.sh 报"注入器未构建" | 先跑 `bash build-injector-macos.sh`；构建需 npm registry 可达 |
| 装完 `dev_*` 工具不存在 | 没重启 web；或重启的不是 web profile。确认 patch 有注入器条目、软链存在 |
| 启动崩 `duplicate loader entry id` | patch 里注入器条目重复。恢复 `.pre-injector.bak`，或解压包自带 `node scripts/fix-patch.mjs` 修复 |
| YAML 解析报错（两个顶层值） | patch 必须是单一顶层值（`[]` 或 `- insert:` 列表二选一） |
| `dev_self_test` 有几项 `[EXPECTED]` | 正常（节流/预检拦截属期望行为），计入 PASS |
| 新会话没出现 Router Standard | 确认 `~/.dsh/.agent-presets/router-standard/agent.cordis.yml` 存在且目录 id 合法；重启后重试 |

## 七、关键文件与路径速查

| 路径 | 作用 |
|---|---|
| `$DSH_HOME/external/dsh-super-injector/` | 注入器插件稳定落点（lib/ + package.json + cordis.patch.yml） |
| `$DSH_HOME/profiles/web/node_modules/@yjh051108/dsh-super-injector` | loader 解析软链 |
| `$DSH_HOME/profiles/web/cordis.patch.yml` (+ `.pre-injector.bak`) | profile patch 配置层 |
| `$DSH_HOME/.agent-presets/router-standard/` | 路由预设（agent.cordis.yml + preset.yml + 两个 mjs） |
| `$DSH_HOME/super-injector/registry.json` | 注入清单（运行时生成，重启自动恢复） |
| build-injector-macos.sh / deploy-macos.sh / rollback-macos.sh | 本方案三个脚本（已在 alan-dev 分支提交） |

## 八、参考

- 注入器手册：`injector/INSTALL.md`、`injector/docs/SPEC.md`（10 条规范铁律）
- 路由预设：`preset/README.md`、`preset/docs/paper.md`、`preset/docs/experiments.md`（P1–P30）
- 套装总览：`README.md`
