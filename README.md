# init

Rootless-first machine bootstrap for bioinformatics and computational biology
development on macOS and Linux. [mise](https://mise.jdx.dev/) is the single
entry point for user-owned tools, shell configuration, repositories, and setup
tasks; it never receives permission to elevate privileges from this project.

| Language | Jump to |
| --- | --- |
| English | [English](#english) |
| 简体中文 | [简体中文](#zh-cn) |

The default source is the official GitHub repository:
`https://github.com/fantasticjoe/init.git`. Mainland-China acceleration is
optional and documented in [Mainland-China network acceleration](#mainland-china-network-acceleration).
Third-party proxies are not official sources and are never required by the
bootstrap implementation.

<a id="english"></a>

## English

## Quick start

The host must already provide `curl`, `git`, and a working POSIX user
environment. Review this repository and preview the plan before applying it:

```bash
curl --proto '=https' --tlsv1.2 -fsSL https://mise.run | sh

~/.local/bin/mise bootstrap \
  --from https://github.com/fantasticjoe/init.git \
  --dry-run

~/.local/bin/mise bootstrap \
  --from https://github.com/fantasticjoe/init.git
```

The first run may ask for confirmation. Add `--yes` only after reviewing the
dry run when using bootstrap from a non-interactive session.

`mise` checks out this project under `$MISE_DATA_DIR/bootstrap-repo` by
default. The legacy `init.sh` URL remains available as a small compatibility
wrapper: it installs mise when needed, then runs the same `bootstrap --from`
command. It does not install system packages itself or edit shell files.

## Local checkout

For review, offline preparation, or an approved source cache, clone first and
run mise from the checkout:

```bash
mkdir -p "$HOME/src"
git clone https://github.com/fantasticjoe/init.git "$HOME/src/init"
cd "$HOME/src/init"
mise bootstrap --from "$PWD" --dry-run
mise bootstrap --from "$PWD"
```

This local form also provides a fallback when GitHub is slow or unreachable
from the target host. The checkout still needs the declared Oh My Zsh and
plugin repositories unless those are already present and valid.

## What bootstrap manages

The user-owned layer includes:

- Oh My Zsh at `~/.oh-my-zsh` and its three configured plugins.
- A managed symlink from `~/.zshrc` to this repository's `dotfiles/zshrc`.
- mise tools: Node.js LTS, stable Rust, Go, uv, jq, yq, ripgrep, fd, fzf, and
  bat.
- Miniforge at `~/miniforge3`, with Conda base auto-activation disabled.
- The diagnostic task `mise run doctor`.

The configuration does not manage your login shell, edit `/etc/shells`, install
Docker, or modify system files.

## Existing `.zshrc` files

The repository manages `~/.zshrc` as a symlink to `dotfiles/zshrc`. mise
refuses to replace an existing regular file or an unrelated symlink. This is
intentional: bootstrap does not silently discard existing configuration.

Back up the existing path under a new name, then explicitly allow the managed
link when you are ready. Choose a path that does not already exist:

```bash
backup="$HOME/.zshrc.before-init"
test ! -e "$backup" || { echo "choose a new backup path" >&2; exit 1; }
mv "$HOME/.zshrc" "$backup"
mise bootstrap \
  --from https://github.com/fantasticjoe/init.git \
  --force-dotfiles
```

Choose a backup name that does not already exist. Restore that backup manually
if you decide not to use the managed configuration.

## Architecture

The ownership boundary is deliberate:

| Layer | Responsibility |
| --- | --- |
| OS / administrator | Kernel, drivers, filesystems, networking, security, shared libraries, and prerequisite system packages |
| mise / user | Dotfiles, Oh My Zsh, Zsh plugins, CLI tools, language runtimes, repositories, and bootstrap tasks |
| Miniforge / Conda | Scientific and bioinformatics environments |
| Rootless containers | Reproducible pipelines and isolated services where the host supports them |

The mise configuration sets `system_packages.sudo = false`. It declares only
the Linux prerequisites `zsh`, `git`, `curl`, and `ca-certificates` for apt,
dnf, and pacman. When one is missing and needs administrator access, mise
reports the command to run; it does not elevate. Ask the system administrator
to install it, then rerun bootstrap.

Ordinary development tools are installed in user space through `[tools]`:
Node.js LTS, stable Rust, Go, uv, jq, yq, ripgrep, fd, fzf, and bat. No
mise-managed Python replaces the scientific Conda workflow.

The configuration deliberately does not manage the login shell. mise's login
shell resource may append an unlisted shell to `/etc/shells`, which conflicts
with this project's no-system-file rule. If your site permits it and zsh is
already listed in `/etc/shells`, change it yourself:

```bash
chsh -s "$(command -v zsh)"
```

Bootstrap remains fully useful when an HPC site disables `chsh`.

## Supported systems

- macOS on Intel (`x86_64`) and Apple Silicon (`arm64`)
- Linux on `x86_64` and `aarch64`, including Ubuntu workstations, servers,
  and HPC/login nodes with the required host prerequisites

The Linux package declarations cover apt, dnf, and pacman hosts. Other Linux
distributions can still use the user-space parts after an administrator
provides `zsh`, `git`, `curl`, and trusted CA certificates.

This project does not install Docker or configure containers. Rootless Podman
is a suitable future workstation/server layer; Apptainer or Singularity is
often the site-managed choice on HPC. Do not assume rootless container storage
works on NFS, Lustre, or GPFS home directories; follow local storage policy.

## Miniforge

Bootstrap installs the official Miniforge release at `~/miniforge3`. The
installer supports Linux `x86_64`/`aarch64` and macOS `x86_64`/`arm64`, verifies
that `~/miniforge3/bin/conda` is executable, and refuses to overwrite an
incomplete prefix. Move an incomplete installation aside or repair it before
rerunning bootstrap.

The bootstrap task always applies:

```bash
conda config --set auto_activate_base false
```

The managed zshrc sources `~/miniforge3/etc/profile.d/conda.sh` directly. It
does not run `conda init`, so Conda never rewrites the file. The `conda` command
and `conda activate ENV` are available after opening a new zsh session, while
the base environment remains inactive by default.

Activate an environment explicitly when you need it:

```bash
conda env list
conda create -n bio python=3.12
conda activate bio
conda deactivate
```

Use mise and uv for ordinary Python utilities. Keep Scanpy, scvi-tools,
PyTorch/CUDA, Snakemake, Bioconda-heavy stacks, and project scientific
environments in Miniforge. Use containers where pipeline-level reproducibility
requires them.

## Idempotency and repository safety

Repeated `mise bootstrap` runs converge on the declared state. Existing valid
Git checkouts and Miniforge installations are reused; the zshrc is a single
managed symlink; and the Conda setting is idempotent. mise refuses dirty Git
repositories, mismatched origins, non-Git repository targets, and dotfile
conflicts instead of resetting or deleting them.

Routine reruns do not update existing Oh My Zsh or plugin checkouts. Use the
explicit update workflow below; it only accepts clean, fast-forward updates.

## Updating

Refresh the bootstrap project and declared repositories, then converge again:

```bash
mise bootstrap \
  --from https://github.com/fantasticjoe/init.git \
  --update
```

If a managed repository is dirty, preserve or commit the changes before
updating. mise will not reset it. Preview an update with `--dry-run` when the
machine has local customization.

## Mainland-China network acceleration

Official GitHub and `mise.run` URLs are the default and should be preferred
when reachable. The choices below are networking workarounds, not part of this
project and not security guarantees.

Recommended order:

1. Use an institutional HTTP(S) proxy, artifact cache, or a pre-approved
   internal Git mirror. This gives your organization a policy and audit point.
2. If no approved cache exists, use a public GitHub proxy only after checking
   its current documentation and trusting its operator. Availability and URL
   formats change frequently. Public examples such as `ghfast.top` and
   `gh-proxy.com` have returned errors or timed out in recent checks, so they
   are not reliable defaults.
3. If GitHub remains unreachable, prepare a local checkout on a network with
   access and run `mise bootstrap --from /path/to/init`. Ask an administrator
   to pre-stage the Oh My Zsh and plugin repositories too; this repository does
   not silently rewrite their official URLs.

Only use the following pattern with a provider that explicitly documents
prefixing a full GitHub URL. Replace the placeholder and inspect the file
before executing it:

```bash
# Example shape only. The prefix and trust policy come from your provider.
MIRROR_PREFIX='https://<approved-provider-prefix>/'
# One public example is `https://gh-proxy.com/`; it may be unavailable, so do
# not use it without checking the provider and your organization's policy.

curl -fsSL "${MIRROR_PREFIX}https://raw.githubusercontent.com/fantasticjoe/init/main/init.sh" \
  -o "$HOME/init.sh"
sed -n '1,220p' "$HOME/init.sh"
bash "$HOME/init.sh" --dry-run

git clone "${MIRROR_PREFIX}https://github.com/fantasticjoe/init.git" \
  "$HOME/src/init"
cd "$HOME/src/init"
mise bootstrap --from "$PWD" --dry-run
```

If the provider also documents proxying `mise.run`, the installer can use the
same shape. Otherwise use `HTTPS_PROXY` with an institutional proxy or obtain
the installer from an approved cache:

```bash
curl --proto '=https' --tlsv1.2 -fsSL \
  "${MIRROR_PREFIX}https://mise.run" | sh
```

The bootstrap still downloads GitHub-hosted repositories declared in
`mise.toml`. If a proxy cannot serve them, use the local-checkout or
institutional-cache fallback instead of mixing unknown sources into the
configuration.

### TUNA Miniforge download

Tsinghua University TUNA publishes Miniforge installers at a stable mirror
path. Select the asset for the machine, inspect it, and install it into the
same prefix that the helper expects. The example below is for Apple Silicon;
use `Miniforge3-Linux-x86_64.sh`, `Miniforge3-Linux-aarch64.sh`, or
`Miniforge3-MacOSX-x86_64.sh` as appropriate:

```bash
asset=Miniforge3-MacOSX-arm64.sh
tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/miniforge3.XXXXXX")"
curl -fL \
  "https://mirrors.tuna.tsinghua.edu.cn/anaconda/miniforge/$asset" \
  -o "$tmp_dir/$asset"
sed -n '1,80p' "$tmp_dir/$asset"
# Compare a checksum with the corresponding official release when one is published.
bash "$tmp_dir/$asset" -b -p "$HOME/miniforge3"
"$HOME/miniforge3/bin/conda" config --set auto_activate_base false
rm -f "$tmp_dir/$asset"
rmdir "$tmp_dir" 2>/dev/null || true
```

After the prefix is valid, a later bootstrap run reuses it and does not
download Miniforge again. Treat a mirror-provided script as untrusted until
you have reviewed its URL, checksum/signature information, and contents.
Never pipe an unfamiliar mirror response directly into `bash`.

## Troubleshooting

Inspect the complete declarative state and the active tool versions:

```bash
mise doctor
mise ls --current
mise run doctor
~/miniforge3/bin/conda info
```

Missing system packages are an administrator boundary, not a reason to rerun
bootstrap with elevated privileges. On an HPC system, site policy may also
prevent changing the login shell or using external networks; the administrator
must provide prerequisites or an approved mirror/cache.

## License

MIT. See `LICENSE`.

<a id="zh-cn"></a>

## 简体中文

### 快速开始

主机需要已有 POSIX 用户环境、`curl` 和 `git`。在 Linux 上，如果缺少
`zsh`、`curl`、`git` 或受信任的 CA 证书，请让管理员预先安装。本项目不会
自动使用 `sudo`。

先把 mise 安装到用户目录，预览变更，再正式执行：

```bash
curl --proto '=https' --tlsv1.2 -fsSL https://mise.run | sh
export PATH="$HOME/.local/bin:$PATH"

mise bootstrap \
  --from https://github.com/fantasticjoe/init.git \
  --dry-run

mise bootstrap \
  --from https://github.com/fantasticjoe/init.git
```

第一次运行可能会要求确认。非交互环境中只有在检查过 dry-run 输出后才添加
`--yes`：

```bash
mise bootstrap \
  --from https://github.com/fantasticjoe/init.git \
  --yes
```

`mise` 默认会把 bootstrap 项目 checkout 到自己的数据目录。旧版 `init.sh`
仍然保留为兼容入口：需要时安装 mise，然后转发相同参数：

```bash
curl -fsSL https://raw.githubusercontent.com/fantasticjoe/init/main/init.sh \
  | bash -s -- --dry-run
curl -fsSL https://raw.githubusercontent.com/fantasticjoe/init/main/init.sh \
  | bash
```

当网络路径不完全可信时，先检查管道中的脚本再执行。wrapper 不会自行安装
系统包、直接修改 shell 文件，也不会为自己获取提权权限。

### 本地 checkout 与重复运行

为了审阅、离线准备，或使用已批准的源码缓存，可以先 clone，再从本地目录
运行 mise：

```bash
mkdir -p "$HOME/src"
git clone https://github.com/fantasticjoe/init.git "$HOME/src/init"
cd "$HOME/src/init"
mise bootstrap --from "$PWD" --dry-run
mise bootstrap --from "$PWD"
```

网络不可达时，本地 checkout 也可以作为 fallback。但除非目标主机已有有效
仓库，checkout 仍需要获取 `mise.toml` 声明的 Oh My Zsh 和插件仓库。

### Bootstrap 管理的内容

用户目录中的管理范围包括：

- `~/.oh-my-zsh` 下的 Oh My Zsh 和配置的三个插件。
- 从本仓库 `dotfiles/zshrc` 指向 `~/.zshrc` 的受管符号链接。
- mise 工具：Node.js LTS、稳定版 Rust、Go、uv、jq、yq、ripgrep、fd、fzf
  和 bat。
- `~/miniforge3` 下的 Miniforge，并关闭 Conda base 自动激活。
- 诊断任务 `mise run doctor`。

配置不会管理登录 shell、修改 `/etc/shells`、安装 Docker 或改动系统文件。
Linux 包声明覆盖 apt、dnf 和 pacman 的前置依赖，但设置了
`system_packages.sudo = false`：缺包时 mise 只报告管理员应执行的操作。

### 已有 `.zshrc` 与用户文件安全

如果 `~/.zshrc` 是普通文件或无关的符号链接，bootstrap 会拒绝覆盖。请使用
一个尚不存在的备份路径，然后重新运行：

```bash
backup="$HOME/.zshrc.before-init"
test ! -e "$backup" || { echo "请选择新的备份路径" >&2; exit 1; }
mv "$HOME/.zshrc" "$backup"
mise bootstrap --from https://github.com/fantasticjoe/init.git
```

确认要替换文件且当前 mise 版本支持后，可以显式使用 `--force-dotfiles`：

```bash
mise bootstrap \
  --from https://github.com/fantasticjoe/init.git \
  --force-dotfiles
```

如果不想使用受管 zshrc，请手动恢复备份。重复运行不会重置或删除脏仓库，
也不会把不完整的 Miniforge 目录当作有效安装。

### 架构与 rootless 边界

| 层 | 责任 |
| --- | --- |
| 操作系统或管理员 | 内核、驱动、文件系统、网络、安全、共享库和前置系统包 |
| mise 与用户 | Dotfiles、Oh My Zsh、插件、CLI 工具、语言运行时、仓库和任务 |
| Miniforge 与 Conda | 科学计算和生物信息学环境 |
| Rootless 容器 | 在站点策略允许时运行可复现流水线和隔离服务 |

缺少 Linux 前置包时，请让管理员安装后重新运行 bootstrap。项目路径不会调用
`sudo`、修改 `/etc/shells` 或安装 rootful 容器运行时。如果站点策略已允许
zsh，可以自行修改登录 shell：

```bash
chsh -s "$(command -v zsh)"
```

该手动步骤不是必须的，受管 HPC 账号也可能禁止它。

### 支持的系统、HPC 与容器

- Intel (`x86_64`) 和 Apple Silicon (`arm64`) macOS。
- `x86_64` 和 `aarch64` Linux，包括具备所需主机依赖的工作站、服务器和
  HPC 登录节点。

其他 Linux 发行版在管理员提供 `zsh`、`git`、`curl` 和受信任 CA 证书后，
也可以使用用户空间部分。

本仓库不安装 Docker，也不配置容器。Rootless Podman 可以作为工作站或服务
器层；HPC 通常由站点统一提供 Apptainer 或 Singularity。不要假设 rootless
容器存储可以在 NFS、Lustre 或 GPFS 的 home 目录上工作，请遵循站点的存储、
网络和作业调度策略。

### Miniforge 与 Conda

helper 会为 Linux `x86_64`/`aarch64` 和 macOS `x86_64`/`arm64` 安装官方
Miniforge 到 `~/miniforge3`，检查 `~/miniforge3/bin/conda` 可执行，并拒绝
覆盖看起来不完整的已有 prefix。

受管 zshrc 会直接加载 `~/miniforge3/etc/profile.d/conda.sh`，不会运行
`conda init`。每次 bootstrap 都会执行：

```bash
conda config --set auto_activate_base false
```

打开新的 zsh 会话后，再显式激活环境：

```bash
conda env list
conda create -n bio python=3.12
conda activate bio
conda deactivate
```

base 环境默认保持非激活。普通 Python 工具使用 mise 和 uv；Scanpy、
scvi-tools、PyTorch/CUDA、Snakemake、重度依赖 Bioconda 的软件栈以及项目
科学环境放在 Conda 中。

如果 `~/miniforge3` 存在但 `bin/conda` 不可执行，请先保留用于检查或移走：

```bash
broken="$HOME/miniforge3"
backup="$HOME/miniforge3.incomplete"
test ! -e "$backup" || { echo "请选择新的备份路径" >&2; exit 1; }
mv "$broken" "$backup"
mise bootstrap --from https://github.com/fantasticjoe/init.git
```

### 中国大陆网络加速

官方 GitHub 和 `mise.run` 地址在可访问时应优先使用。下面的方案只是网络
绕行手段，不属于本项目，也不是安全保证。

推荐顺序：

1. 优先使用机构 HTTP(S) 代理、制品缓存或已批准的内部 Git 镜像，让组织能够
   统一制定策略并审计来源。
2. 没有批准的缓存时，只有在查看当前文档并信任运营方的前提下使用公共
   GitHub 代理。可用性和 URL 格式经常变化。`ghfast.top`、`gh-proxy.com`
   等公共示例在近期检查中曾返回错误或超时，不应作为可靠默认值。
3. GitHub 仍不可达时，在可联网的环境准备本地 checkout，再运行
   `mise bootstrap --from /path/to/init`。同时请管理员预置 Oh My Zsh 和插件
   仓库；本项目不会暗中改写它们的官方 URL。

只有当服务商明确说明支持给完整 GitHub URL 添加前缀时，才使用此模式。请替换
占位符，先检查文件再执行：

```bash
# 仅为 URL 形状示例。前缀和信任策略由你的服务商提供。
MIRROR_PREFIX='https://<approved-provider-prefix>/'
# 公共示例包括 `https://gh-proxy.com/`，可能不可用；使用前必须检查服务商
# 和所在机构的策略。

curl -fsSL "${MIRROR_PREFIX}https://raw.githubusercontent.com/fantasticjoe/init/main/init.sh" \
  -o "$HOME/init.sh"
sed -n '1,220p' "$HOME/init.sh"
bash "$HOME/init.sh" --dry-run

git clone "${MIRROR_PREFIX}https://github.com/fantasticjoe/init.git" \
  "$HOME/src/init"
cd "$HOME/src/init"
mise bootstrap --from "$PWD" --dry-run
```

如果服务商也明确支持代理 `mise.run`，安装器可以使用同样的形式；否则请通过
`HTTPS_PROXY` 使用机构代理，或从已批准的缓存取得安装器：

```bash
curl --proto '=https' --tlsv1.2 -fsSL \
  "${MIRROR_PREFIX}https://mise.run" | sh
```

Bootstrap 仍会下载 `mise.toml` 中声明的 GitHub 仓库。如果代理不能提供这些
仓库，请停止并使用本地 checkout 或机构缓存，不要把未知来源混入配置。

#### 使用 TUNA 下载 Miniforge

清华大学 TUNA 提供稳定路径的 Miniforge 安装器。请按机器选择 asset，先检查
内容，再安装到 helper 使用的同一 prefix。下面以 Apple Silicon 为例；其他机器
使用 `Miniforge3-Linux-x86_64.sh`、`Miniforge3-Linux-aarch64.sh` 或
`Miniforge3-MacOSX-x86_64.sh`：

```bash
asset=Miniforge3-MacOSX-arm64.sh
tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/miniforge3.XXXXXX")"
curl -fL \
  "https://mirrors.tuna.tsinghua.edu.cn/anaconda/miniforge/$asset" \
  -o "$tmp_dir/$asset"
sed -n '1,80p' "$tmp_dir/$asset"
# 官方发布对应校验值时，应与其 checksum 对照。
bash "$tmp_dir/$asset" -b -p "$HOME/miniforge3"
"$HOME/miniforge3/bin/conda" config --set auto_activate_base false
rm -f "$tmp_dir/$asset"
rmdir "$tmp_dir" 2>/dev/null || true
```

prefix 有效后，之后的 bootstrap 会复用它，不再重复下载 Miniforge。镜像提供
的脚本在执行前都应视为不可信：检查 URL、checksum/签名信息和脚本内容。不要
把陌生镜像的响应直接通过管道交给 `bash`。

### 更新、诊断与故障排查

更新前保留本地改动，并在确认后运行：

```bash
mise bootstrap \
  --from https://github.com/fantasticjoe/init.git \
  --update
```

在本地 checkout 中运行项目任务，再运行 mise 和 Conda 检查：

```bash
cd "$HOME/src/init"
mise doctor
mise ls --current
mise run doctor
~/miniforge3/bin/conda info
```

常见恢复规则：

- 缺少 Linux 包：请管理员安装，不要使用 `sudo` 重跑。
- 管理仓库有未提交改动：用 `git -C /path/to/repository status` 检查，提交
  或保留改动后再执行 `--update`。
- Git origin 不匹配或路径不是 Git 仓库：选择 origin 正确的干净 checkout；
  bootstrap 不会重置路径。
- Miniforge prefix 不完整：按上面的方式移走，不能让安装器覆盖它。
- HPC 禁止网络或 `chsh`：使用站点批准的缓存，并让管理员处理系统依赖和
  登录 shell 策略。

### 许可证

MIT。见 [`LICENSE`](LICENSE)。
