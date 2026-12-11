#!/bin/bash

# 定义颜色输出
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# 仓库内的配置文件和脚本目录
CONFIG_DIR="./config"
SCRIPTS_DIR="./scripts"

echo -e "${GREEN}>>> 开始执行 Oh-My-Zsh 一键安装与配置脚本...${NC}"

# 1. 前置检查
# -------------------------------------------
echo -e "${YELLOW}>>> 正在检查必要工具...${NC}"

if ! command -v git &>/dev/null; then
  echo -e "${RED}错误: 未找到 git，请先安装 git。${NC}"
  exit 1
fi

if ! command -v curl &>/dev/null; then
  echo -e "${RED}错误: 未找到 curl，请先安装 curl。${NC}"
  exit 1
fi

if ! command -v zsh &>/dev/null; then
  echo -e "${RED}错误: 未找到 zsh，请先安装 zsh (例如: sudo apt install zsh 或 brew install zsh)。${NC}"
  exit 1
fi

# 检查 config 目录下是否存在 venv.zsh-theme
if [ ! -f "$CONFIG_DIR/venv.zsh-theme" ]; then
  echo -e "${RED}错误: 未找到 '$CONFIG_DIR/venv.zsh-theme' 文件。请确保该文件存在。${NC}"
  exit 1
fi

# 2. 安装 Oh-My-Zsh (如果未安装)
# -------------------------------------------
if [ ! -d "$HOME/.oh-my-zsh" ]; then
  echo -e "${GREEN}>>> 正在安装 Oh-My-Zsh...${NC}"
  # 使用 --unattended 参数避免安装后直接进入 zsh 导致脚本中断
  sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended
else
  echo -e "${YELLOW}>>> Oh-My-Zsh 已安装，跳过安装步骤。${NC}"
fi

# 定义自定义目录路径
ZSH_CUSTOM=${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}

# 3. 安装插件
# -------------------------------------------
echo -e "${GREEN}>>> 正在安装插件...${NC}"

# 安装 zsh-autosuggestions
if [ ! -d "${ZSH_CUSTOM}/plugins/zsh-autosuggestions" ]; then
  echo "正在克隆 zsh-autosuggestions..."
  git clone https://github.com/zsh-users/zsh-autosuggestions ${ZSH_CUSTOM}/plugins/zsh-autosuggestions
else
  echo "zsh-autosuggestions 已存在，跳过。"
fi

# 安装 zsh-syntax-highlighting
if [ ! -d "${ZSH_CUSTOM}/plugins/zsh-syntax-highlighting" ]; then
  echo "正在克隆 zsh-syntax-highlighting..."
  git clone https://github.com/zsh-users/zsh-syntax-highlighting.git ${ZSH_CUSTOM}/plugins/zsh-syntax-highlighting
else
  echo "zsh-syntax-highlighting 已存在，跳过。"
fi

# 4. 拷贝自定义主题
# -------------------------------------------
echo -e "${GREEN}>>> 正在配置自定义主题 venv...${NC}"
cp "$CONFIG_DIR/venv.zsh-theme" "$ZSH_CUSTOM/themes/"
echo "已将 venv.zsh-theme 拷贝至 $ZSH_CUSTOM/themes/"

# 5. 修改 .zshrc 配置
# -------------------------------------------
ZSHRC="$HOME/.zshrc"

# 备份 .zshrc
BACKUP="${ZSHRC}.bak.$(date +%s)"
cp "$ZSHRC" "$BACKUP"
echo "已备份原配置为 $BACKUP"

# 判断操作系统类型以适配 sed 命令 (macOS 的 sed 写法略有不同)
OS="$(uname)"
if [ "$OS" == "Darwin" ]; then
  # macOS
  SED_CMD="sed -i ''"
else
  # Linux
  SED_CMD="sed -i"
fi

# 修改主题为 venv
# 查找 ZSH_THEME="..." 并替换
$SED_CMD 's/^ZSH_THEME=".*"/ZSH_THEME="venv"/' "$ZSHRC"

# 启用插件
# 注意：这里假设 .zshrc 是默认生成的，包含 plugins=(git)。
# 我们将其替换为包含新插件的列表。
if grep -q "plugins=(git)" "$ZSHRC"; then
  $SED_CMD 's/^plugins=(git)/plugins=(git zsh-autosuggestions zsh-syntax-highlighting)/' "$ZSHRC"
else
  # 如果用户已经修改过插件列表，使用追加模式可能会破坏格式，这里做保守处理
  echo -e "${YELLOW}警告: 未在 .zshrc 中找到默认的 'plugins=(git)' 配置。${NC}"
  echo -e "${YELLOW}请手动编辑 ~/.zshrc，确保 plugins 列表中包含: zsh-autosuggestions zsh-syntax-highlighting${NC}"
fi

echo -e "${GREEN}>>> 配置更新完成。${NC}"

# 6. 配置 .myfunc
# -------------------------------------------
if [ -f "$SCRIPTS_DIR/.myfunc" ]; then
  cp "$SCRIPTS_DIR/.myfunc" "$HOME/.myfunc"
  echo -e "${GREEN}>>> 已拷贝 .myfunc 至 $HOME/.myfunc${NC}"
  touch $HOME/.ai.api_base_key
  echo -e "${GREEN}>>> 已创建 $HOME/.ai.api_base_key，可添加 OPENAI_API_BASE 和 OPENAI_API_KEY 到当前文件中${NC}"
else
  echo -e "${YELLOW}警告: 未找到 .myfunc，跳过。${NC}"
fi

if ! grep -qE "^[[:space:]]*(source|\.)[[:space:]]+.*/\.myfunc[\"']?[[:space:]]*$" "$ZSHRC"; then
  echo 'source $HOME/.myfunc' >>"$ZSHRC"
  echo -e "${GREEN}>>> 已添加 .myfunc 到 $ZSHRC${NC}"
fi

# 7. 配置 conda
# -------------------------------------------
CONDARC_SRC="$CONFIG_DIR/.condarc"
if [ -f "$CONDARC_SRC" ]; then
  cp "$CONDARC_SRC" "$HOME/.condarc"
  echo -e "${GREEN}>>> 已拷贝 .condarc 至 $HOME/.condarc${NC}"
else
  echo -e "${YELLOW}警告: 未找到 .condarc，跳过。${NC}"
fi

CONDA_ROOT="$HOME/miniforge3"
CONDA_BIN="$(command -v conda)"

if [ -z "$CONDA_BIN" ] && [ ! -x "$CONDA_ROOT/bin/conda" ]; then
  echo -e "${GREEN}>>> 正在下载 miniforge ...${NC}"
  INSTALLER_DIR="$(mktemp -d)"
  INSTALLER="$INSTALLER_DIR/Miniforge3-$(uname)-$(uname -m).sh"
  curl -fL -o "$INSTALLER" "https://github.com/conda-forge/miniforge/releases/latest/download/$(basename "$INSTALLER")"
  # -b 批处理模式：自动接受许可协议、不修改 shell 配置；-p 指定安装目录
  bash "$INSTALLER" -b -p "$CONDA_ROOT"
  rm -rf "$INSTALLER_DIR"
fi

CONDA_BIN="${CONDA_BIN:-$CONDA_ROOT/bin/conda}"

# 先清空已有初始化块再写入，避免重复 conda init 导致 PS1 被反复改写
"$CONDA_BIN" init --reverse zsh >/dev/null 2>&1
"$CONDA_BIN" init zsh

# 8. 更改默认 Shell 并提示
# -------------------------------------------
CURRENT_SHELL=$(basename "$SHELL")
if [ "$CURRENT_SHELL" != "zsh" ]; then
  echo -e "${YELLOW}>>> 正在尝试将默认 Shell 切换为 zsh (可能需要输入密码)...${NC}"
  chsh -s "$(which zsh)"
fi

# 9. 拷贝 bin/* 脚本到 .local/bin 中
# -------------------------------------------
if [ ! -d "$HOME/.local/bin/" ]; then
  echo -e "${GREEN}>>> 创建 $HOME/.local/bin...${NC}"
  mkdir -p $HOME/.local/bin/
fi

cp ./bin/* $HOME/.local/bin
echo -e "${GREEN}>>> 拷贝 $(ls -1 bin | tr '\n' ' ') 到 $HOME/.local/bin/ 中"
if ! grep -q 'export PATH=$HOME/.local/bin:$PATH' "$HOME/.zshrc"; then
  echo 'export PATH=$HOME/.local/bin:$PATH' >>"$HOME/.zshrc"
  echo -e "${GREEN}>>> 添加 $HOME/.local/bin/ 到 PATH 中"
fi

# 10. 配置 pip 与 uv 的 Python 镜像
# -------------------------------------------
# uv 不读取 pip.conf，需要单独的 uv.toml
PYPI_INDEX_URL="https://mirrors.aliyun.com/pypi/simple"
PYPI_INDEX_HOST="${PYPI_INDEX_URL#*://}"
PYPI_INDEX_HOST="${PYPI_INDEX_HOST%%/*}"

mkdir -p "$HOME/.config/pip"
cat >"$HOME/.config/pip/pip.conf" <<EOF
[global]
index-url = ${PYPI_INDEX_URL}
[install]
trusted-host = ${PYPI_INDEX_HOST}
EOF
echo -e "${GREEN}>>> 已生成 $HOME/.config/pip/pip.conf${NC}"

mkdir -p "$HOME/.config/uv"
cat >"$HOME/.config/uv/uv.toml" <<EOF
[[index]]
url = "${PYPI_INDEX_URL}"
default = true
EOF
echo -e "${GREEN}>>> 已生成 $HOME/.config/uv/uv.toml${NC}"

# 11. 安装 uv 及常用工具
# -------------------------------------------
if ! command -v uv &>/dev/null && [ ! -x "$HOME/.local/bin/uv" ]; then
  echo -e "${GREEN}>>> 正在安装 uv...${NC}"
  # PATH 由本脚本统一维护，禁止 installer 再次改写 shell 配置
  curl -LsSf https://astral.sh/uv/install.sh | env UV_NO_MODIFY_PATH=1 sh
fi

UV_BIN="$(command -v uv)"
UV_BIN="${UV_BIN:-$HOME/.local/bin/uv}"

echo -e "${GREEN}>>> 正在安装 uv 工具...${NC}"
"$UV_BIN" tool install streamdown
"$UV_BIN" tool install pyzhihu-cli

# 12. 安装 Monaco 字体
# -------------------------------------------
if [ "$OS" == "Darwin" ]; then
  echo -e "${YELLOW}>>> macOS 自带 Monaco 字体，跳过。${NC}"
else
  echo -e "${GREEN}>>> 正在安装 Monaco 字体...${NC}"
  mkdir -p "$HOME/.fonts"
  FONT_TMP="$(mktemp)"
  if curl -fsSL -o "$FONT_TMP" https://github.com/taodongl/monaco.ttf/raw/master/monaco.ttf; then
    mv "$FONT_TMP" "$HOME/.fonts/monaco.ttf"
    fc-cache -f >/dev/null 2>&1
    echo -e "${GREEN}>>> 已安装 Monaco 字体到 $HOME/.fonts/monaco.ttf${NC}"
  else
    rm -f "$FONT_TMP"
    echo -e "${YELLOW}警告: Monaco 字体下载失败，跳过。${NC}"
  fi
fi

echo -e "${GREEN}======================================================${NC}"
echo -e "${GREEN}   安装与配置全部完成！ ${NC}"
echo -e "${GREEN}   当前主题已设置为: venv ${NC}"
echo -e "${GREEN}   已安装插件: zsh-autosuggestions, zsh-syntax-highlighting ${NC}"
echo -e "${GREEN}   已配置 .myfunc ${NC}"
echo -e "${GREEN}   已配置 conda init 与 .condarc ${NC}"
echo -e "${GREEN}   已配置 pip 与 uv 的 Python 镜像 ${NC}"
echo -e "${GREEN}   已安装 uv 工具: streamdown, pyzhihu-cli ${NC}"
echo -e "${GREEN}   已安装 Monaco 字体 ${NC}"
echo -e "${GREEN}======================================================${NC}"
echo -e "${YELLOW}请执行以下命令立即生效：${NC}"
echo -e "    source ~/.zshrc"
echo -e "${YELLOW}或者直接输入 'zsh' 进入新环境。${NC}"
