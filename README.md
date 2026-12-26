<h1 align="center">
  <img src="assets/logo.svg" alt="init" width="246">
</h1>

<p align="center">
  <a href="https://github.com/fantasticjoe/init/releases/latest"><img src="https://img.shields.io/github/v/release/fantasticjoe/init?label=version&amp;logo=github&amp;color=087f83&amp;labelColor=24292f" alt="Latest stable release"></a>
  <a href="https://github.com/fantasticjoe/init/actions/workflows/check.yml?query=branch%3Amain+event%3Apush"><img src="https://github.com/fantasticjoe/init/actions/workflows/check.yml/badge.svg?branch=main&amp;event=push" alt="CI on main"></a>
</p>

在新服务器上按需配置运行时、开发工具、Shell 和科研环境。默认使用当前账号，可先离线预览，再确认执行。

Set up a new Linux or macOS account with an interactive Bash installer, selectable [mise](https://mise.jdx.dev/) tools and an optional scientific Python environment.

[简体中文](#zh-cn) · [English](#english) · [Checks](#checks) · [MIT](LICENSE)

<a id="zh-cn"></a>

## 简体中文

### 从新账号开始

使用目标账号登录。把可信版本的**整个仓库**放在一个长期保留的目录里。脚本会读取同一份代码里的工具清单、安装模块和 Shell 配置。

```bash
git clone https://github.com/fantasticjoe/init.git "$HOME/init" &&
  cd "$HOME/init" &&
  ./init.sh --list &&
  ./init.sh
```

菜单里输入 `1,4` 可以组合运行时和 Zsh，也可以直接输入 `python,uv,git`。核对安装计划，输入 `y` 执行。回车取消，选单里也可输入 `q` 退出。终端设置 `NO_COLOR=1` 可关闭颜色。

### 服务器没有 Git

在可信电脑的仓库根目录运行[打包脚本](scripts/package.py)。它按清单收集当前工作区文件，不会递归打包本地配置、缓存或 Git 历史。打包需要 Python 3，服务器运行安装脚本只需要 Bash 和下文列出的基础命令。

```bash
python3 scripts/package.py
```

把 `dist/init-kit.tar.gz` 和 `dist/init-kit.tar.gz.sha256` 传到服务器的同一空目录。通过可信渠道核对摘要文件的内容，再从该目录运行以下命令。校验失败或目标目录已存在时会停止，避免覆盖已有文件。

```bash
(
  set -e
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum -c init-kit.tar.gz.sha256
  else
    shasum -a 256 -c init-kit.tar.gz.sha256
  fi
  mkdir "$HOME/init"
  tar -xzf init-kit.tar.gz -C "$HOME/init"
  cd "$HOME/init"
  ./init.sh --profile runtime --dry-run
)
```

预览通过后运行 `"$HOME/init/init.sh"` 进入菜单。便携包只包含安装程序和配套文件，安装工具仍需要访问上游服务。请保留整个解压目录，单独复制 `init.sh` 会缺少模块。

### 选哪些组件

| 编号 | 套餐 | 内容 |
| --- | --- | --- |
| 1 | `runtime` | Python 3.13、uv、Node.js LTS |
| 2 | `dev` | runtime、Go、Rust stable 和 cli |
| 3 | `cli` | jq、yq、ripgrep（rg）、fd、fzf、bat |
| 4 | `shell` | Zsh、Oh My Zsh、自动建议、语法高亮和 `~/.zshrc` 链接 |
| 5 | `science` | 独立 Miniforge、Conda 的 Zsh 补全和 uv |
| 6 | `full` | dev、shell、science。系统编译工具 `native` 单独选择 |

**无 sudo** 的常用流程如下。`--dry-run` 只读取本机状态，不访问网络、不调用 sudo、不安装 mise。执行后可以在当前 Bash 或 Zsh 中加载工具。

```bash
cd "$HOME/init"
./init.sh --profile runtime,shell --no-sudo --dry-run
./init.sh --profile runtime,shell --no-sudo
./init.sh --profile runtime,shell --doctor
cd "$HOME"
source "$HOME/init/dotfiles/activate"
python3 --version
node --version
zsh
```

Linux 下如果选中的 Shell 功能需要 Git 或 Zsh，机器上又没有，默认通过 [mise 的 conda 后端](https://mise.jdx.dev/dev-tools/backends/conda.html) 在用户目录安装缺失的命令。这条路径不依赖 Miniforge。已有可用命令会直接复用。

**有 sudo** 且需要系统包时，单独传入 `--sudo`。不要执行 `sudo ./init.sh`。

```bash
cd "$HOME/init"
./init.sh --only dev,shell,native --skip rust --sudo --dry-run
./init.sh --only dev,shell,native --skip rust --sudo
./init.sh --only dev,shell,native --skip rust --doctor
```

仅在 Linux 缺依赖时通过 `/usr/bin/sudo` 调用系统包管理器。支持 apt-get、dnf、pacman。apt-get 安装前更新索引，不执行系统升级。包管理器可能一并安装依赖。工具、Git 仓库和个人配置仍由当前账号管理。没有终端时 sudo 使用 `-n`，需要密码就停止。直接以 root 登录时必须显式指定 `--allow-root`，此时所有下载程序都将以 root 身份运行，优先使用普通账号。

### 精确选择和自动化

`--profile` 接受套餐列表。`--only` 可以混选套餐、工具名或阶段，可以重复传入。两者选一个，最后用 `--skip` 排除组件。同一项只处理一次。脚本会保留既有安装，省略某项不会卸载它。

```bash
(
  set -e
  cd "$HOME/init"
  selection=(--only python,uv --no-sudo)
  ./init.sh "${selection[@]}" --dry-run
  ./init.sh "${selection[@]}" --jobs 2 --yes
  ./init.sh "${selection[@]}" --doctor
)
```

上面的 Bash 示例适合无人值守任务。预览只核对计划与本机前置条件，安装失败会立即停止。诊断会检查同一组工具是否已启用。用 `./init.sh --help` 查看完整参数。

| 参数或阶段 | 行为 |
| --- | --- |
| `mise` / `tools` | 只准备 mise / 安装 [mise.toml](mise.toml) 的全部工具 |
| `git` / `zsh` | 单独准备命令，不修改启动文件 |
| `repos` / `dotfiles` | 分别管理三个 Git 仓库和 `~/.zshrc` |
| `conda` / `task` | 两者都安装或修复 Miniforge 和补全 |
| `packages` | 单独检查主机的 Git、Zsh、curl 和 Linux CA，缺包时可用 `--sudo` |
| `native` | 检查 cc、c++、make、pkg-config。缺少时可用 `--sudo` 补齐 Linux 工具链 |
| `--jobs N` | 一次交给 mise 批量安装，默认并发 4，可设 1 到 16 |
| `--doctor` | 只检查所选组件，不执行安装。需要的前置条件缺失时返回非零 |
| `--yes` | 跳过最后确认。无终端执行安装时必须传入。不会授权 sudo 或覆盖文件 |

未选择具体组件时，预览、诊断和 `--yes` 都以 `full` 为准。自动化任务建议始终写明组件。参数错误返回 2，环境或安装失败返回非零，可能保留上游退出码。

### 遇到问题时

| 现象 | 处理方式 |
| --- | --- |
| 只想保留自己的 `~/.zshrc` | 使用 `--profile shell --skip dotfiles` 只准备仓库和 Git。需要 Zsh 命令时改用 `--only repos,zsh`，自行配置启动文件 |
| 提示 `Different mise default` 或 `Missing active tools` | 在项目目录外检查 `mise config ls` 和 `mise ls --global`，核实版本和配置优先级。用 `--skip` 保留自己的版本 |
| 显示 `SHA-256 mismatch` | 停止安装，检查网络代理和固定发布文件。不要执行下载文件或用本地摘要替换固定摘要 |
| 无人值守任务无法提权 | 确认目标账号权限。需要交互认证时，在终端单独安装依赖，再以 `--no-sudo` 运行任务 |

### 安装结果和恢复

- **命令生效**。Bash 启动文件保持原样。可在 Bash 或 Zsh 中执行 `source "$HOME/init/dotfiles/activate"`，或把这行加入自己的启动文件。受管 Zsh 自动加载。定时任务可在项目目录外执行 `"$HOME/.local/bin/mise" exec -- node --version`，已有系统 mise 时用它的实际路径。
- **工具**。优先复用已有 mise，否则安装到 `~/.local/bin/mise`。一批安装成功后，才在 `~/.config/mise/conf.d/` 为新增工具创建独立的 `init-*.toml`。已有默认版本冲突时，参见上面的排查表。首装时 mise 可能先提示尚未启用工具，最终以脚本的 `Active tools` 和诊断结果为准。
- **Shell**。已有普通文件或其他链接时默认停止。先检查内容，再用 `./init.sh --only dotfiles --backup-zshrc`。原路径会移动到唯一的 `~/.zshrc.before-init.*/.zshrc`，准确位置会打印出来。恢复时先用 `readlink "$HOME/.zshrc"` 核实链接指向本仓库，再移开链接并把备份移回。保留仓库目录，更新前审阅 [dotfiles/zshrc](dotfiles/zshrc)。脚本不会修改登录 Shell。
- **Git**。新仓库按[固定提交](scripts/lib/shell.sh)安装。原有 checkout 只检查来源、必要文件和已跟踪的改动，不重置或自动更新。使用自己信任的 home，尤其要检查已有的自定义插件。
- **科研环境**。`~/miniforge3/condarc.d/init.yaml` 关闭 base 自动激活，补全生成在 `~/miniforge3/var/init/`。补全使用[独立的生成命令](https://conda-incubator.github.io/conda-completion/reference/cli/)，不会改写 `~/.zshrc` 或 `~/.condarc`。安装补全依赖时 Conda 可能更新 base 中的依赖。项目依赖放到独立环境。
- **中断**。脚本保留已成功的阶段。排除网络、校验或权限问题后用原命令复跑。`~/miniforge3` 残缺时先修复或改名保留。遇到 `~/.init.lock` 先确认没有其他进程在安装，再用 `rmdir "$HOME/.init.lock"` 清理空锁目录。

```bash
conda create -n bio python=3.12
conda activate bio
conda deactivate
```

<a id="mainland-china-network-help"></a>

### 平台、网络与更新

适用于 Linux（glibc）和 macOS 的 x86_64、ARM64。需要 Bash 3.2+ 和常用 Unix 命令。首次下载需要可信 CA、curl 或支持 HTTPS 的 GNU Wget、sha256sum 或 shasum。安装 mise 还需 tar、gzip。Miniforge 安装路径不能含空格。极简系统连这些基础工具都缺少时，先由管理员准备，或通过 `--sudo` 补装支持的缺包。HPC 站点的驱动、容器和共享存储遵循管理员策略。

在中国大陆或受限网络中，优先使用机构的 `HTTPS_PROXY`、制品缓存或内网 Git 镜像。复制仓库只解决源码交付，仍需访问选中组件的上游及签名服务。公共代理和 TUNA 等镜像的可用性与内容可能变化。使用镜像时必须对照[固定的官方发布文件和摘要](scripts/lib/download.sh)，不要绕过 TLS、摘要或签名检查。脚本固定了 mise 和 Miniforge 的首装包，其他工具版本由 mise 与 conda-forge 解析，跨时间安装的版本可能变化。

Git 用户审阅更新后执行 `git pull --ff-only`，再预览和复跑所选套餐。便携包用户可解压到新目录，核对后切换 `~/.zshrc` 指向的仓库，确认能正常启动再移走旧目录。从家目录执行 `mise upgrade node` 可单独更新工具。脚本不会自动切换现有 Git checkout 的提交。

### 平台验证

在 [GitHub Actions](https://github.com/fantasticjoe/init/actions) 查看对应提交的测试结果。每次推送都会在多版本 Ubuntu、macOS 和不同 CPU 架构上运行离线测试。Windows 测试便携包构建和 Git Bash 拒绝安装的行为。Alpine 测试 musl 环境能否在下载前安全退出。当前安装目标是 glibc Linux 和 macOS。

主分支还会在最小化容器里实际安装工具，覆盖无 sudo、受限 sudo、root、重复执行和非交互 SSH。每日完整安装会验证最新上游依赖。发布时会通过全部检查后再附加便携包和摘要。详见[平台矩阵、手动演练和本地复现说明](https://github.com/fantasticjoe/init/blob/main/ci/README.md)。

### 已在使用 mise 的账号

`./init.sh` 只从 [mise.toml](mise.toml) 的 `[tools]` 读取工具清单和版本，按命令行选择安装。运行时会忽略当前项目的工具配置。自定义 `MISE_CONFIG_DIR` 或 `XDG_CONFIG_HOME` 时，配置路径须位于当前用户的家目录内，且各级目录都由该用户持有、不经过符号链接。

原有 [mise bootstrap](https://mise.jdx.dev/bootstrap.html) 入口仍然可用。它使用 mise 自己的信任和覆盖规则，`--only` 按阶段选择。审阅并信任仓库后，可在仓库目录预览。

```bash
mise bootstrap --dry-run --only repos,dotfiles,task
```

| 配置段 | 作用 |
| --- | --- |
| `[settings]` | 关闭自动安装工具和自动提权 |
| `[bootstrap.packages]` / `[bootstrap.repos]` | Linux 基础包、Oh My Zsh 与两个插件的来源 |
| `[dotfiles]` / `[tools]` | Zsh 链接、工具与版本 |
| `[tasks.bootstrap]` / `[tasks.doctor]` | 安装 Miniforge 与补全、检查主机前置条件和 Shell、Conda |

`mise run doctor` 面向上述 bootstrap 流程。仅检查自选开发工具时使用 `./init.sh --doctor --profile dev`。

---

<a id="english"></a>

## English

### First login

Sign in as the target user. Keep the complete trusted checkout in a stable directory. The installer loads its catalog, modules and shell files from that directory.

```bash
git clone https://github.com/fantasticjoe/init.git "$HOME/init" &&
  cd "$HOME/init" &&
  ./init.sh --list &&
  ./init.sh
```

Enter `1,4` for runtimes and Zsh, or enter names such as `python,uv,git`. Review the plan and enter `y` to apply. Enter cancels at either prompt. Use `q` to quit the menu or `NO_COLOR=1` for plain output.

### Servers without Git

Run the [packaging script](scripts/package.py) from a trusted checkout. It reads an explicit list of working tree files and excludes local settings, caches and Git history. Only the packaging machine needs Python 3. The installer needs Bash and the standard utilities listed below.

```bash
python3 scripts/package.py
```

Transfer `dist/init-kit.tar.gz` and `dist/init-kit.tar.gz.sha256` to the same empty directory on the server. Confirm the checksum file through a trusted channel, then run this block there. It stops on verification failure or if the destination already exists.

```bash
(
  set -e
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum -c init-kit.tar.gz.sha256
  else
    shasum -a 256 -c init-kit.tar.gz.sha256
  fi
  mkdir "$HOME/init"
  tar -xzf init-kit.tar.gz -C "$HOME/init"
  cd "$HOME/init"
  ./init.sh --profile runtime --dry-run
)
```

After a successful preview, run `"$HOME/init/init.sh"` to open the menu. The kit contains the installer and its support files. Installing tools still requires upstream access. Keep the entire extracted directory. A standalone `init.sh` lacks the required modules.

### Choose an environment

| Key | Profile | Includes |
| --- | --- | --- |
| 1 | `runtime` | Python 3.13, uv, Node.js LTS |
| 2 | `dev` | runtime, Go, stable Rust and cli |
| 3 | `cli` | jq, yq, ripgrep (rg), fd, fzf and bat |
| 4 | `shell` | Zsh, Oh My Zsh, autosuggestions, syntax highlighting and a `~/.zshrc` link |
| 5 | `science` | Standalone Miniforge, Conda completion for Zsh and uv |
| 6 | `full` | dev, shell and science. Select `native` separately for host compilers |

**Without sudo**, preview locally, install and check the same selection. A dry run makes no network requests, installs nothing and never calls sudo.

```bash
cd "$HOME/init"
./init.sh --profile runtime,shell --no-sudo --dry-run
./init.sh --profile runtime,shell --no-sudo
./init.sh --profile runtime,shell --doctor
cd "$HOME"
source "$HOME/init/dotfiles/activate"
python3 --version
node --version
zsh
```

On Linux, the installer reuses available shell commands. Missing Git or Zsh required by the selected shell features can be installed under your account through [mise’s conda backend](https://mise.jdx.dev/dev-tools/backends/conda.html). This works without Miniforge.

**With sudo**, opt in only when you want system packages installed. Run as your own user. Avoid `sudo ./init.sh`.

```bash
cd "$HOME/init"
./init.sh --only dev,shell,native --skip rust --sudo --dry-run
./init.sh --only dev,shell,native --skip rust --sudo
./init.sh --only dev,shell,native --skip rust --doctor
```

Only missing Linux prerequisites trigger `/usr/bin/sudo` with apt-get, dnf or pacman. The apt path refreshes the package index first. No full system upgrade runs. The package manager may install dependencies. User tools, repositories and dotfiles stay under your account. Without a terminal, sudo runs with `-n` and fails if authentication is needed. Direct root logins require `--allow-root` and run downloaded programs as root. Prefer an ordinary account.

### Individual components and automation

Choose profiles with `--profile` or mix profiles, individual tools and stages with `--only`. Both flags accept comma-separated values and can be repeated individually. Apply `--skip` to exclude items. Selections are deduplicated and additive. Omitting an item leaves it installed.

```bash
(
  set -e
  cd "$HOME/init"
  selection=(--only python,uv --no-sudo)
  ./init.sh "${selection[@]}" --dry-run
  ./init.sh "${selection[@]}" --jobs 2 --yes
  ./init.sh "${selection[@]}" --doctor
)
```

This unattended Bash example stops on the first error. The preview checks the plan and local prerequisites. Diagnostics verify that the same tools are active. See `./init.sh --help` for all options.

| Option or stage | Behavior |
| --- | --- |
| `mise` / `tools` | Prepare mise alone or install all tools in [mise.toml](mise.toml) |
| `git` / `zsh` | Prepare the command without touching startup files |
| `repos` / `dotfiles` | Manage the three Git checkouts or just the `~/.zshrc` link |
| `conda` / `task` | Install or repair Miniforge and completion |
| `packages` | Check host Git, Zsh, curl and Linux CA certificates. Add `--sudo` to install missing packages |
| `native` | Check cc, c++, make and pkg-config. Add `--sudo` to install missing Linux build tools |
| `--jobs N` | Install in one mise batch with 1 to 16 jobs, default 4 |
| `--doctor` | Check the selection without installing. Missing requirements fail the check |
| `--yes` | Skip final confirmation. Required for unattended installs. Grants no sudo or file replacement permissions |

With no selection, preview, diagnostics and `--yes` target `full`. Always specify a selection in automation. Invalid arguments return 2. Installation and environment failures return nonzero and may propagate the upstream exit code.

### Troubleshooting

| Symptom | Action |
| --- | --- |
| Keep an existing `~/.zshrc` | Use `--profile shell --skip dotfiles` for the repositories and Git. Use `--only repos,zsh` to include the Zsh command. Configure your own startup file |
| `Different mise default` or `Missing active tools` | Outside the checkout, run `mise config ls` and `mise ls --global` to inspect precedence and versions. Use `--skip` to keep your own version |
| `SHA-256 mismatch` | Stop and check your proxy and the pinned upstream release. Never run the download or replace a pin with the local digest |
| Unattended sudo fails | Check the account permissions. If authentication requires a terminal, install host prerequisites interactively and rerun the job with `--no-sudo` |

### Activation and recovery

- **Shell access**. In Bash or Zsh run `source "$HOME/init/dotfiles/activate"`. You can add it to your own startup file. The installer leaves Bash startup files intact. Managed Zsh activates automatically. For jobs outside the checkout, use `"$HOME/.local/bin/mise" exec -- node --version` or substitute the actual path of an existing mise.
- **Tools**. The installer reuses mise or places it at `~/.local/bin/mise`. New `init-*.toml` fragments under `~/.config/mise/conf.d/` are published after the batch succeeds. If a global version conflicts, see the troubleshooting table. During installation mise may report tools are not active yet. Look for the final `Active tools` result and run the checks.
- **Dotfiles**. A conflicting `~/.zshrc` stops the run. Inspect it, then use `./init.sh --only dotfiles --backup-zshrc`. The installer prints the unique `~/.zshrc.before-init.*/.zshrc` backup. To restore, verify the target with `readlink "$HOME/.zshrc"`, move the managed link aside and move the backup back. Keep the checkout and review changes to [dotfiles/zshrc](dotfiles/zshrc) before updating. Your login shell stays unchanged.
- **Git**. New checkouts use [pinned commits](scripts/lib/shell.sh). Existing checkouts are checked for expected origins, required files and tracked changes. The installer never resets or auto-updates them. Use a trusted home directory and inspect existing custom plugins.
- **Conda**. `~/miniforge3/condarc.d/init.yaml` disables automatic base activation. [Completion generation](https://conda-incubator.github.io/conda-completion/reference/cli/) targets `~/miniforge3/var/init/`, leaving `~/.zshrc` and `~/.condarc` untouched. Installing completion may update dependencies in base. Keep project dependencies in separate environments.
- **Interrupted runs**. Successful stages remain installed. Correct any network, verification or permission error and rerun the same selection. Preserve or repair an incomplete `~/miniforge3` first. If `~/.init.lock` remains, check that no other install is running before using `rmdir "$HOME/.init.lock"` on the empty lock directory.

```bash
conda create -n bio python=3.12
conda activate bio
conda deactivate
```

### Platforms, mainland China networks and updates

Use Linux with glibc or macOS on x86_64 or ARM64. You need Bash 3.2+ and standard Unix utilities. Initial downloads require trusted CA certificates, curl or HTTPS-capable GNU Wget, and sha256sum or shasum. Installing mise also needs tar and gzip. The Miniforge installer rejects spaces in its prefix. On minimal hosts request prerequisites from the administrator or use `--sudo` for supported packages. Follow local policies for drivers, containers and HPC storage.

For restricted networks, prefer an institutional `HTTPS_PROXY`, artifact cache or internal Git mirror. Copying the repository transfers source only. Selected tools and signature services still require connectivity. Public proxies and mirrors such as TUNA may change. Check any mirrored files against the [pinned upstream assets and digests](scripts/lib/download.sh). Keep TLS, digest and signature verification enabled. The initial mise and Miniforge releases are pinned. Tool and dependency versions resolved through mise and conda-forge may change over time.

Review incoming changes, use `git pull --ff-only` and preview the selection again. For a kit update, extract into a fresh directory. Review it, switch the managed `~/.zshrc` link and verify startup before removing the old directory. Use `mise upgrade node` from home to upgrade a tool explicitly. Existing shell repositories stay at their current commits.

### Platform checks

See [GitHub Actions](https://github.com/fantasticjoe/init/actions) for results on a specific commit. Pushes run offline tests on several Ubuntu and macOS versions and CPU architectures. Windows checks kit creation and the Git Bash refusal path. Alpine checks that musl is rejected before downloads. Installation targets remain glibc Linux and macOS.

Main also tests real installs in minimal containers, including unprivileged users, limited sudo, root, repeat runs and non-interactive SSH. Daily full installs check live dependencies. Published releases receive the kit and checksum after all checks pass. See the [matrix and verification guide](https://github.com/fantasticjoe/init/blob/main/ci/README.md) for manual runs and local reproduction.

### If you already use mise

`./init.sh` reads tool names and versions from `[tools]` in [mise.toml](mise.toml) and applies the command-line selection. Tool installation ignores the current project configuration. If you override `MISE_CONFIG_DIR` or `XDG_CONFIG_HOME`, keep the configuration inside your home directory. Every directory along the path must belong to you and be free of symlinks.

The original [mise bootstrap](https://mise.jdx.dev/bootstrap.html) entry point retains its own trust and replacement rules. Its `--only` selects stages. After reviewing and trusting the checkout, preview from its root.

```bash
mise bootstrap --dry-run --only repos,dotfiles,task
```

| Section | Purpose |
| --- | --- |
| `[settings]` | Disables automatic tool installation and sudo |
| `[bootstrap.packages]` / `[bootstrap.repos]` | Linux prerequisites, Oh My Zsh and the two plugin sources |
| `[dotfiles]` / `[tools]` | Zsh symlink, tool catalog and versions |
| `[tasks.bootstrap]` / `[tasks.doctor]` | Install Miniforge with completion and check host prerequisites, shell and Conda |

Use `mise run doctor` for this bootstrap workflow. Use `./init.sh --doctor --profile dev` to check the user-level development tools.

<a id="checks"></a>

## Checks

Run from the checkout with Git, Python 3.11+, Zsh and ShellCheck available. Tests use temporary homes, restricted command paths, simulated download failures and real pseudo-terminals. They never install host packages.

```bash
python3 -B -m unittest discover -s tests -v
shellcheck -ax init.sh scripts/*.sh dotfiles/activate
zsh -fn dotfiles/zshrc
zsh -fn dotfiles/activate
```

The packaging tests check file membership, permissions, checksums, repeatability and symlink rejection. Keep the allowlist in [scripts/package.py](scripts/package.py) up to date when adding installer files.

When changing the catalog, keep one `name = "version"` per line in `[tools]`. Keep profile descriptions and executable mappings in sync. For release updates compare each asset and SHA-256 with the official [mise releases](https://github.com/jdx/mise/releases) and [Miniforge releases](https://github.com/conda-forge/miniforge/releases) before editing the pins.
