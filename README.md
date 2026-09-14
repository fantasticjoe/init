# init

Rootless-first bootstrap for bioinformatics and computational biology work on
macOS and Linux. It uses [mise](https://mise.jdx.dev/) to install tools in your
user account, configure Zsh, and prepare a small Conda base. It does not ask for
`sudo` and does not edit system files.

| Language | Jump to |
| --- | --- |
| English | [English](#english) |
| 简体中文 | [简体中文](#zh-cn) |

The normal source is the official repository:
`https://github.com/fantasticjoe/init.git`. Help for slow or blocked GitHub
connections is in [Mainland-China network help](#mainland-china-network-help).

<a id="english"></a>

## English

### 1. Before you start

You need:

- macOS or Linux
- `curl` and `git`
- On Linux, `zsh` and trusted CA certificates
- A normal user account; this project does not use `sudo`

Open a terminal. You can stop after the check in step 5 if you only want the
standard installation.

### 2. Install mise

Run the official installer, then make the new command available in this
terminal:

```bash
curl --proto '=https' --tlsv1.2 -fsSL https://mise.run | sh
export PATH="$HOME/.local/bin:$PATH"
mise --version
```

If `mise --version` prints a version, continue. If your shell still cannot
find `mise`, use `~/.local/bin/mise` in the commands below.

### 3. Preview the changes

`--dry-run` only shows what would change. It does not install anything:

```bash
mise bootstrap \
  --from https://github.com/fantasticjoe/init.git \
  --dry-run
```

Read the output. Pay special attention to the proposed `~/.zshrc` symlink and
the user directories that will be created.

### 4. Apply the changes

When the preview looks right, run the same command without `--dry-run`:

```bash
mise bootstrap \
  --from https://github.com/fantasticjoe/init.git
```

The first run may ask you to confirm. In a non-interactive job, add `--yes`
only after you have reviewed a successful dry run:

```bash
mise bootstrap \
  --from https://github.com/fantasticjoe/init.git \
  --yes
```

Open a new Zsh window after installation so that the managed shell settings are
loaded.

### 5. Check that it worked

Run the project diagnostic task:

```bash
mise run doctor
```

It checks `mise`, Zsh, Git, curl, the Oh My Zsh repositories, the managed
`~/.zshrc` link, and the Miniforge/Conda setting. You can also inspect the
current tools with:

```bash
mise ls --current
~/miniforge3/bin/conda info
```

### 6. What it changes

The bootstrap manages these user-owned paths:

- `~/.oh-my-zsh` and two Zsh plugins
- `~/.zshrc` as a symlink to `dotfiles/zshrc`
- Node.js LTS, stable Rust, Go, uv, jq, yq, ripgrep, fd, fzf, and bat through mise
- Miniforge at `~/miniforge3`, with Conda base auto-activation disabled
- Conda's Zsh completion from the `conda-completion` package
- The diagnostic task `mise run doctor`

It does **not** change your login shell, edit `/etc/shells`, install Docker, or
modify other system files. On Linux, missing `zsh`, `git`, `curl`, or CA
certificates are reported for an administrator to install.

### Optional: install only selected parts

You do not have to run the full bootstrap. `--only` selects bootstrap stages;
it does not select one individual repository or tool. Preview first:

```bash
mise bootstrap \
  --from https://github.com/fantasticjoe/init.git \
  --only packages,repos,dotfiles \
  --dry-run
```

For a complete Zsh setup, apply that same command without `--dry-run`:

```bash
mise bootstrap \
  --from https://github.com/fantasticjoe/init.git \
  --only packages,repos,dotfiles
```

This installs Linux prerequisites when needed, checks out Oh My Zsh and the
two configured plugins, and creates the managed `~/.zshrc` symlink. It does
not install mise-managed tools or Miniforge. If those prerequisites are already
available, `--only repos,dotfiles` is enough.

Other useful selections are:

| Goal | `--only` value |
| --- | --- |
| Linux prerequisites | `packages` |
| Oh My Zsh and plugins | `repos` |
| Managed `~/.zshrc` link | `dotfiles` |
| mise tools such as Node.js and Rust | `tools` |
| Miniforge task | `task` |

The existing `.zshrc` and repository safety checks still apply. For example,
an existing unrelated `.zshrc` or a checkout with the wrong Git origin will
still stop the selected run instead of being overwritten.

### How `mise.toml` is organized

`mise.toml` is the installation plan. The full `mise bootstrap` command reads
these sections and converges the machine toward the declared state:

| Section | What it controls | This project declares |
| --- | --- | --- |
| `[settings]` | Global mise behavior | `system_packages.sudo = false`, so missing system packages are reported instead of installed with `sudo` |
| `[bootstrap.packages]` | Host package-manager prerequisites | `zsh`, `git`, `curl`, and CA certificates for Linux `apt`, `dnf`, and `pacman` |
| `[bootstrap.repos]` | Git repositories cloned into user-owned paths | Oh My Zsh plus `zsh-autosuggestions` and `zsh-syntax-highlighting` |
| `[dotfiles]` | Files linked or copied into your home directory | `~/.zshrc` links to this repository's `dotfiles/zshrc` |
| `[tools]` | User-space tools managed by mise | Node.js LTS, stable Rust, Go, uv, jq, yq, ripgrep, fd, fzf, and bat |
| `[tasks.*]` | Repeatable project commands | `bootstrap` installs/configures Miniforge and completion; `doctor` checks the result |

The section names also explain the selective commands: `--only packages` reads
`[bootstrap.packages]`, `--only repos` reads `[bootstrap.repos]`,
`--only dotfiles` reads `[dotfiles]`, `--only tools` reads `[tools]`, and `--only task`
runs the configured bootstrap task. The `doctor` task is manual:

```bash
mise run doctor
```

There are two different commands with the word "bootstrap":

- `mise bootstrap` is mise's built-in workflow for packages, repositories,
  dotfiles, tools, and the bootstrap task.
- `mise run bootstrap` runs this project's `[tasks.bootstrap]` task only, which
  installs/configures Miniforge. It does not perform the complete workflow.

The complete declarative source is [`mise.toml`](mise.toml). The shell content
it links is [`dotfiles/zshrc`](dotfiles/zshrc); the task implementations are in
[`scripts/`](scripts/).

### 7. If you already have `~/.zshrc`

Bootstrap will not overwrite a regular file or an unrelated symlink. Back it up
to a path that does not exist, then run bootstrap again:

```bash
backup="$HOME/.zshrc.before-init"
test ! -e "$backup" || { echo "choose another backup path" >&2; exit 1; }
mv "$HOME/.zshrc" "$backup"
mise bootstrap \
  --from https://github.com/fantasticjoe/init.git
```

Only use `--force-dotfiles` when you have checked the existing link and really
want the repository to replace it:

```bash
mise bootstrap \
  --from https://github.com/fantasticjoe/init.git \
  --force-dotfiles
```

To undo this choice, remove the managed link and move your backup back to
`~/.zshrc` manually.

### 8. Use Conda after installation

The managed Zsh file loads Conda but leaves the `base` environment off. Start a
new terminal and activate an environment only when you need it:

```bash
conda env list
conda create -n bio python=3.12
conda activate bio
conda deactivate
```

Use mise and uv for ordinary Python utilities. Keep Scanpy, scvi-tools,
PyTorch/CUDA, Snakemake, Bioconda-heavy stacks, and project scientific
environments in Conda.

The bootstrap installs the maintained `conda-completion` package from
conda-forge and runs `conda completion install zsh`. It does not use the older
`conda-zsh-completion` Oh My Zsh plugin, and it does not run `conda init`, so
Conda does not rewrite the managed `~/.zshrc`. To repair or add completion to an
existing Miniforge installation, rerun:

```bash
mise bootstrap \
  --from https://github.com/fantasticjoe/init.git \
  --only task
```

This project expects the standalone Miniforge prefix at `~/miniforge3`. A
Homebrew Miniforge prefix under `/opt/homebrew/Caskroom` is not used by the
bootstrap configuration. If an older checkout remains at
`~/.oh-my-zsh/custom/plugins/conda-zsh-completion`, it is no longer loaded; remove
it manually only after checking that no other Zsh configuration uses it.

### 9. Update or use a local checkout

To refresh this repository and clean managed checkouts:

```bash
mise bootstrap \
  --from https://github.com/fantasticjoe/init.git \
  --update
```

Updates refuse to reset dirty Git repositories. Commit or preserve local
changes first, and use `--dry-run` when you are unsure.

For review, an offline hand-off, or an approved internal mirror, use a local
checkout:

```bash
mkdir -p "$HOME/src"
git clone https://github.com/fantasticjoe/init.git "$HOME/src/init"
cd "$HOME/src/init"
mise trust
mise bootstrap --from "$PWD" --dry-run
mise bootstrap --from "$PWD"
```

The checkout is only the bootstrap source. Oh My Zsh and its plugins still need
to be reachable, or already present as valid Git checkouts.

<a id="mainland-china-network-help"></a>

### 10. Mainland-China network help

Use the official GitHub and `mise.run` URLs whenever they work. If they are
slow or blocked, try these options in order:

1. Use an institutional HTTP(S) proxy, artifact cache, or approved internal Git
   mirror. Keep the commands above unchanged when the proxy handles the network.
2. Prepare the local checkout on a network that can reach GitHub, copy it to the
   target machine, and run `mise bootstrap --from /path/to/init`.
3. Use a public GitHub proxy only as a last resort. Check its current
   documentation and trust its operator first. Services such as `ghfast.top`
   and `gh-proxy.com` can be unavailable or change their URL format; they are
   not official project sources.

If a provider explicitly documents prefixing a complete GitHub URL, the pattern
looks like this. Replace the placeholder, inspect the downloaded script, and do
not pipe an unfamiliar mirror response directly into `bash`:

```bash
MIRROR_PREFIX='https://<approved-provider-prefix>/'

git clone "${MIRROR_PREFIX}https://github.com/fantasticjoe/init.git" \
  "$HOME/src/init"
cd "$HOME/src/init"
mise trust
mise bootstrap --from "$PWD" --dry-run
mise bootstrap --from "$PWD"
```

The same provider may document a way to fetch `mise.run`. If it does not, use
an institutional `HTTPS_PROXY` or an approved package/cache for installing
mise. The bootstrap still downloads the GitHub repositories listed in
`mise.toml`; do not silently replace those URLs with unknown sources.

#### Optional: TUNA Miniforge mirror

If GitHub is reachable only through an approved Miniforge mirror, install that
one component first. Choose the asset for your machine, inspect the installer,
and use the same prefix (`~/miniforge3`) that bootstrap expects:

```bash
asset=Miniforge3-MacOSX-arm64.sh
tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/miniforge3.XXXXXX")"
curl -fL \
  "https://mirrors.tuna.tsinghua.edu.cn/anaconda/miniforge/$asset" \
  -o "$tmp_dir/$asset"
sed -n '1,80p' "$tmp_dir/$asset"
bash "$tmp_dir/$asset" -b -p "$HOME/miniforge3"
"$HOME/miniforge3/bin/conda" config --set auto_activate_base false
rm -f "$tmp_dir/$asset"
rmdir "$tmp_dir" 2>/dev/null || true
```

Use `Miniforge3-Linux-x86_64.sh`, `Miniforge3-Linux-aarch64.sh`, or
`Miniforge3-MacOSX-x86_64.sh` on other supported architectures. Compare the
checksum with the corresponding official release when one is published.

### 11. Troubleshooting

| Symptom | What to do |
| --- | --- |
| `mise: command not found` | Run `export PATH="$HOME/.local/bin:$PATH"`, or use `~/.local/bin/mise`. |
| Bootstrap refuses `~/.zshrc` | Back up the existing path as shown in step 7; do not delete it blindly. |
| Linux prerequisite is missing | Ask the administrator to install `zsh`, `git`, `curl`, and CA certificates, then rerun bootstrap. |
| `~/miniforge3` is incomplete | Move it to a new backup name, then rerun bootstrap. |
| GitHub cannot be reached | Use an approved proxy/cache or the local-checkout method in step 10. |

For a full state report, run:

```bash
mise doctor
mise run doctor
```

### 12. Compatibility wrapper and limits

The legacy `init.sh` remains as a small wrapper. It installs mise when needed
and forwards arguments to `mise bootstrap`; it does not install system packages
or edit shell files by itself:

```bash
curl -fsSL https://raw.githubusercontent.com/fantasticjoe/init/main/init.sh \
  -o "$HOME/init.sh"
sed -n '1,220p' "$HOME/init.sh"
bash "$HOME/init.sh" --dry-run
```

Supported hosts are Intel/Apple Silicon macOS and `x86_64`/`aarch64` Linux.
Rootless Podman may suit workstations and servers; HPC sites often provide
Apptainer or Singularity. Follow local policy for containers and for home
directories on NFS, Lustre, or GPFS.

### 13. License

MIT. See [LICENSE](LICENSE).

<a id="zh-cn"></a>

## 简体中文

### 1. 开始前准备

你需要：

- macOS 或 Linux
- `curl` 和 `git`
- Linux 还需要 `zsh` 和受信任的 CA 证书
- 普通用户账号；本项目不会使用 `sudo`

打开终端即可。只想完成标准安装时，做到第 5 步的检查就够了。

### 2. 安装 mise

先安装官方 mise，再把它加入当前终端的 PATH：

```bash
curl --proto '=https' --tlsv1.2 -fsSL https://mise.run | sh
export PATH="$HOME/.local/bin:$PATH"
mise --version
```

如果能看到版本号，就可以继续。如果终端仍提示找不到 `mise`，把下面命令中
所有 `mise` 换成 `~/.local/bin/mise`。

### 3. 先预览，不会修改文件

`--dry-run` 只显示计划，不会安装任何东西：

```bash
mise bootstrap \
  --from https://github.com/fantasticjoe/init.git \
  --dry-run
```

请先看输出，尤其注意 `~/.zshrc` 将变成符号链接，以及哪些用户目录会被创建。

### 4. 正式安装

确认预览内容没问题后，去掉 `--dry-run` 再运行一次：

```bash
mise bootstrap \
  --from https://github.com/fantasticjoe/init.git
```

第一次运行可能会要求确认。非交互环境只有在确认 dry-run 输出后，才添加 `--yes`：

```bash
mise bootstrap \
  --from https://github.com/fantasticjoe/init.git \
  --yes
```

安装完成后，请重新打开一个 Zsh 终端，让新的配置生效。

### 5. 检查是否成功

运行项目自带的检查任务：

```bash
mise run doctor
```

它会检查 `mise`、Zsh、Git、curl、Oh My Zsh 仓库、受管的 `~/.zshrc` 链接，以及
Miniforge/Conda 设置。还可以查看工具和 Conda 状态：

```bash
mise ls --current
~/miniforge3/bin/conda info
```

### 6. 它会改什么

安装只管理用户目录中的内容：

- `~/.oh-my-zsh` 和两个 Zsh 插件
- 让 `~/.zshrc` 链接到本仓库的 `dotfiles/zshrc`
- 通过 mise 安装 Node.js LTS、稳定版 Rust、Go、uv、jq、yq、ripgrep、fd、fzf、bat
- 把 Miniforge 安装到 `~/miniforge3`，并关闭 Conda base 自动激活
- 从 `conda-completion` 包安装 Conda 的 Zsh 补全
- 提供 `mise run doctor` 检查任务

它不会修改登录 shell、`/etc/shells`，不会安装 Docker，也不会修改其他系统文件。
Linux 缺少 `zsh`、`git`、`curl` 或 CA 证书时，只会提示管理员处理。

### 可选：只安装需要的组件

不一定要执行完整 bootstrap。`--only` 选择的是 bootstrap 阶段，不是某一个单独的
仓库或工具。建议先预览：

```bash
mise bootstrap \
  --from https://github.com/fantasticjoe/init.git \
  --only packages,repos,dotfiles \
  --dry-run
```

如果你只想配置一套完整的 Zsh，确认预览没问题后，运行同一命令但去掉
`--dry-run`：

```bash
mise bootstrap \
  --from https://github.com/fantasticjoe/init.git \
  --only packages,repos,dotfiles
```

这会在需要时准备 Linux 前置包，下载 Oh My Zsh 和两个插件，并创建受管的
`~/.zshrc` 符号链接；不会安装 mise 工具，也不会安装 Miniforge。如果这些前置条件
已经具备，可以只使用 `--only repos,dotfiles`。

其他常用选择：

| 目的 | `--only` 值 |
| --- | --- |
| Linux 前置包 | `packages` |
| Oh My Zsh 和插件 | `repos` |
| 受管的 `~/.zshrc` 链接 | `dotfiles` |
| Node.js、Rust 等 mise 工具 | `tools` |
| Miniforge 任务 | `task` |

已有 `.zshrc` 和 Git 仓库的安全检查仍然有效。例如，已有的无关 `.zshrc`，或远端地址
不匹配的 checkout，仍会让所选阶段停止，不会被静默覆盖。

### `mise.toml` 每一部分的作用

`mise.toml` 就是安装计划。完整的 `mise bootstrap` 会读取下面这些部分，并把电脑
逐步调整到声明的状态：

| 部分 | 控制什么 | 本项目中的内容 |
| --- | --- | --- |
| `[settings]` | mise 的全局行为 | `system_packages.sudo = false`，缺少系统包时只提示，不会调用 `sudo` |
| `[bootstrap.packages]` | 系统包管理器的前置依赖 | 为 Linux 的 `apt`、`dnf`、`pacman` 声明 `zsh`、`git`、`curl` 和 CA 证书 |
| `[bootstrap.repos]` | 克隆到用户目录的 Git 仓库 | Oh My Zsh，以及 `zsh-autosuggestions` 和 `zsh-syntax-highlighting` |
| `[dotfiles]` | 链接或复制到 home 目录的文件 | 把 `~/.zshrc` 链接到本仓库的 `dotfiles/zshrc` |
| `[tools]` | 由 mise 管理的用户空间工具 | Node.js LTS、稳定版 Rust、Go、uv、jq、yq、ripgrep、fd、fzf 和 bat |
| `[tasks.*]` | 可以重复运行的项目命令 | `bootstrap` 安装并配置 Miniforge 和补全；`doctor` 检查安装结果 |

这些部分也对应前面的单独安装命令：`--only packages` 读取
`[bootstrap.packages]`，`--only repos` 读取 `[bootstrap.repos]`，`--only
dotfiles` 读取 `[dotfiles]`，`--only tools` 读取 `[tools]`，`--only task`
运行配置的 bootstrap 任务。`doctor` 需要手动运行：

```bash
mise run doctor
```

这里有两个都带有 “bootstrap” 的命令，作用不同：

- `mise bootstrap` 是 mise 内置的完整流程，会处理系统包、仓库、dotfiles、工具和
  bootstrap 任务。
- `mise run bootstrap` 只运行本项目 `[tasks.bootstrap]` 任务，也就是安装/配置
  Miniforge；它不会执行完整流程。

完整配置见 [`mise.toml`](mise.toml)。它链接的 shell 配置见
[`dotfiles/zshrc`](dotfiles/zshrc)，任务脚本见 [`scripts/`](scripts/)。

### 7. 已经有 `.zshrc` 怎么办

如果 `~/.zshrc` 是普通文件或无关的符号链接，bootstrap 会拒绝覆盖。请先备份到
一个不存在的新路径，再重新运行：

```bash
backup="$HOME/.zshrc.before-init"
test ! -e "$backup" || { echo "请选择新的备份路径" >&2; exit 1; }
mv "$HOME/.zshrc" "$backup"
mise bootstrap \
  --from https://github.com/fantasticjoe/init.git
```

只有在确认确实要替换现有链接时，才使用 `--force-dotfiles`：

```bash
mise bootstrap \
  --from https://github.com/fantasticjoe/init.git \
  --force-dotfiles
```

以后不想使用受管配置时，请手动删除链接，再把备份移回 `~/.zshrc`。不要直接删除
还没检查过的用户配置。

### 8. 安装后如何使用 Conda

受管的 Zsh 配置会加载 Conda，但默认不打开 `base` 环境。重新打开终端后，需要时
再手动激活：

```bash
conda env list
conda create -n bio python=3.12
conda activate bio
conda deactivate
```

普通 Python 工具使用 mise 和 uv。Scanpy、scvi-tools、PyTorch/CUDA、Snakemake、
重度依赖 Bioconda 的软件栈，以及项目科学环境，建议放在 Conda 环境中。

bootstrap 会从 conda-forge 安装维护中的 `conda-completion`，并运行
`conda completion install zsh`。它不再使用旧的 `conda-zsh-completion` Oh My Zsh
插件，也不会运行 `conda init`，因此 Conda 不会改写受管的 `~/.zshrc`。如果已有
Miniforge 但缺少补全，可以重新运行：

```bash
mise bootstrap \
  --from https://github.com/fantasticjoe/init.git \
  --only task
```

本项目约定 Miniforge 安装在 `~/miniforge3`。Homebrew 的
`/opt/homebrew/Caskroom` 下的 Miniforge 不属于本 bootstrap 配置。如果旧的
`~/.oh-my-zsh/custom/plugins/conda-zsh-completion` checkout 还在，它已经不会被加载；
确认没有其他 Zsh 配置使用后，再手动删除。

### 9. 更新或使用本地 checkout

想更新本仓库和受管的干净 checkout 时运行：

```bash
mise bootstrap \
  --from https://github.com/fantasticjoe/init.git \
  --update
```

更新不会重置有改动的 Git 仓库。请先提交或保存本地改动；不确定时先加
`--dry-run` 预览。

审阅代码、准备离线安装，或使用已批准的内部镜像时，可以先 clone 到本地：

```bash
mkdir -p "$HOME/src"
git clone https://github.com/fantasticjoe/init.git "$HOME/src/init"
cd "$HOME/src/init"
mise trust
mise bootstrap --from "$PWD" --dry-run
mise bootstrap --from "$PWD"
```

本地 checkout 只解决 bootstrap 源码的位置；Oh My Zsh 和插件仓库仍需可访问，或已
经作为有效 Git checkout 放在目标位置。

### 10. 中国大陆网络帮助

能访问时，优先使用官方 GitHub 和 `mise.run` 地址。访问慢或失败时，按以下顺序尝试：

1. 使用机构 HTTP(S) 代理、制品缓存或已经批准的内部 Git 镜像。代理能处理网络时，
   README 前面的命令不需要改。
2. 在能访问 GitHub 的网络环境先准备本地 checkout，再复制到目标机器，运行
   `mise bootstrap --from /path/to/init`。
3. 公共 GitHub 代理只作为最后手段。使用前查看当前文档并确认信任运营方。
   `ghfast.top`、`gh-proxy.com` 等服务可能失效或改变 URL 格式，不是本项目的官方源。

只有服务商明确说明“可以给完整 GitHub URL 加前缀”时，才使用下面的形式。请替换占位符，
先检查内容，不要把陌生镜像的响应直接通过管道交给 `bash`：

```bash
MIRROR_PREFIX='https://<approved-provider-prefix>/'

git clone "${MIRROR_PREFIX}https://github.com/fantasticjoe/init.git" \
  "$HOME/src/init"
cd "$HOME/src/init"
mise trust
mise bootstrap --from "$PWD" --dry-run
mise bootstrap --from "$PWD"
```

如果服务商也明确支持代理 `mise.run`，可以按它的文档安装 mise；否则使用机构的
`HTTPS_PROXY`，或从已批准的缓存/软件包安装。`mise.toml` 中的 Oh My Zsh 和插件仍然
来自 GitHub；代理无法提供时，请使用本地 checkout 或机构缓存，不要混入未知来源。

#### 可选：使用清华 TUNA Miniforge 镜像

如果只是 Miniforge 下载慢，可以单独使用 TUNA 镜像。根据机器选择安装包，先检查脚本，
并安装到 bootstrap 约定的 `~/miniforge3`：

```bash
asset=Miniforge3-MacOSX-arm64.sh
tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/miniforge3.XXXXXX")"
curl -fL \
  "https://mirrors.tuna.tsinghua.edu.cn/anaconda/miniforge/$asset" \
  -o "$tmp_dir/$asset"
sed -n '1,80p' "$tmp_dir/$asset"
bash "$tmp_dir/$asset" -b -p "$HOME/miniforge3"
"$HOME/miniforge3/bin/conda" config --set auto_activate_base false
rm -f "$tmp_dir/$asset"
rmdir "$tmp_dir" 2>/dev/null || true
```

其他架构请使用 `Miniforge3-Linux-x86_64.sh`、`Miniforge3-Linux-aarch64.sh` 或
`Miniforge3-MacOSX-x86_64.sh`。官方发布提供校验值时，请进行比对。镜像脚本在检查前
都应视为不可信，绝不要直接 `curl ... | bash`。

### 11. 常见问题

| 现象 | 处理方法 |
| --- | --- |
| `mise: command not found` | 执行 `export PATH="$HOME/.local/bin:$PATH"`，或直接使用 `~/.local/bin/mise`。 |
| bootstrap 拒绝处理 `~/.zshrc` | 按第 7 步先备份，不要直接删除。 |
| Linux 缺少前置包 | 请管理员安装 `zsh`、`git`、`curl` 和 CA 证书，再重新运行。 |
| `~/miniforge3` 不完整 | 改名保留后重新运行 bootstrap。 |
| GitHub 无法访问 | 使用批准的代理/缓存，或按第 10 步使用本地 checkout。 |

完整检查可以运行：

```bash
mise doctor
mise run doctor
```

### 12. 兼容入口与边界

旧版 `init.sh` 仍然保留为兼容入口。它只负责在需要时安装 mise，再把参数转交给
`mise bootstrap`；不会自行安装系统包或修改 shell 文件：

```bash
curl -fsSL https://raw.githubusercontent.com/fantasticjoe/init/main/init.sh \
  -o "$HOME/init.sh"
sed -n '1,220p' "$HOME/init.sh"
bash "$HOME/init.sh" --dry-run
```

支持 Intel/Apple Silicon macOS，以及 `x86_64`/`aarch64` Linux。工作站或服务器可以
考虑 Rootless Podman；HPC 通常由站点提供 Apptainer 或 Singularity。容器、NFS、Lustre、
GPFS 和作业调度都要遵循所在机构的规定。

### 13. 许可证

MIT，见 [LICENSE](LICENSE)。
