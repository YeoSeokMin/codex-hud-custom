#!/usr/bin/env bash
#
# install.sh - Install codex-hud with automatic shell alias configuration
#

set -e

# Colors
RED=$'\033[0;31m'
GREEN=$'\033[0;32m'
YELLOW=$'\033[1;33m'
BLUE=$'\033[0;34m'
CYAN=$'\033[0;36m'
BOLD=$'\033[1m'
NC=$'\033[0m'

# Get the directory where this script is located
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WRAPPER_PATH="$SCRIPT_DIR/bin/codex-hud"
BACKUP_FILE="$HOME/.codex-hud-backup-aliases"
MARKER="# codex-hud alias"
SOURCE_MARKER="# codex-hud: load bashrc"

# Print functions
error() { echo -e "${RED}오류:${NC} $1" >&2; exit 1; }
warn() { echo -e "${YELLOW}경고:${NC} $1" >&2; }
info() { echo -e "${GREEN}[확인]${NC} $1"; }
step() { echo -e "${BLUE}==>${NC} $1"; }
header() { echo -e "\n${BOLD}${CYAN}$1${NC}\n"; }

# Check if a command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Detect OS for package manager
detect_os() {
    if [[ "$OSTYPE" == "darwin"* ]]; then
        echo "macos"
    elif [[ -f /etc/debian_version ]]; then
        echo "debian"
    elif [[ -f /etc/redhat-release ]]; then
        echo "redhat"
    elif [[ -f /etc/arch-release ]]; then
        echo "arch"
    elif [[ -f /etc/alpine-release ]]; then
        echo "alpine"
    else
        echo "unknown"
    fi
}

# Install tmux automatically
install_tmux() {
    local os
    os=$(detect_os)
    
    step "tmux 설치 중..."
    
    case "$os" in
        macos)
            if command_exists brew; then
                brew install tmux
            else
                error "Homebrew를 찾을 수 없습니다. 먼저 Homebrew를 설치하세요: https://brew.sh"
            fi
            ;;
        debian)
            if command_exists sudo; then
                sudo apt-get update && sudo apt-get install -y tmux
            else
                apt-get update && apt-get install -y tmux
            fi
            ;;
        redhat)
            if command_exists sudo; then
                sudo yum install -y tmux || sudo dnf install -y tmux
            else
                yum install -y tmux || dnf install -y tmux
            fi
            ;;
        arch)
            if command_exists sudo; then
                sudo pacman -S --noconfirm tmux
            else
                pacman -S --noconfirm tmux
            fi
            ;;
        alpine)
            if command_exists sudo; then
                sudo apk add tmux
            else
                apk add tmux
            fi
            ;;
        *)
            error "tmux 자동 설치를 위한 OS를 감지할 수 없습니다.

tmux를 수동으로 설치하세요:
  Linux (Debian/Ubuntu): sudo apt install tmux
  Linux (RHEL/CentOS):   sudo yum install tmux
  Linux (Arch):          sudo pacman -S tmux
  macOS:                 brew install tmux"
            ;;
    esac
    
    # Verify installation
    if command_exists tmux; then
        info "tmux 설치 완료!"
    else
        error "tmux 설치에 실패했습니다. 수동으로 설치하세요."
    fi
}

# Check and install dependencies
check_dependencies() {
    step "의존성 확인 중..."
    
    # Check Node.js
    if ! command_exists node; then
        error "Node.js가 필요하지만 설치되어 있지 않습니다.
        
Node.js 18+ 설치: https://nodejs.org/"
    fi
    
    local node_version
    node_version=$(node --version | sed 's/v//' | cut -d. -f1)
    if [[ "$node_version" -lt 18 ]]; then
        error "Node.js 18+가 필요합니다 (현재: v$node_version)"
    fi
    info "Node.js $(node --version)"
    
    # Check npm
    if ! command_exists npm; then
        error "npm이 필요하지만 설치되어 있지 않습니다."
    fi
    info "npm $(npm --version)"
    
    # Check tmux - offer to install if missing
    if ! command_exists tmux; then
        warn "tmux가 설치되어 있지 않습니다."
        echo ""
        read -p "tmux를 자동으로 설치할까요? [Y/n] " -n 1 -r
        echo ""
        if [[ $REPLY =~ ^[Yy]$ ]] || [[ -z $REPLY ]]; then
            install_tmux
        else
            warn "HUD 표시에는 tmux가 필요합니다. 나중에 설치할 수 있습니다."
        fi
    else
        info "tmux $(tmux -V)"
    fi
    
    # Check codex (optional)
    if command_exists codex; then
        info "codex CLI 발견"
    else
        warn "PATH에서 codex CLI를 찾을 수 없습니다. 설치: https://github.com/openai/codex"
    fi
}

# Detect user's shell
detect_shell() {
    local shell_name
    shell_name=$(basename "$SHELL")
    echo "$shell_name"
}

# Get zsh rc file location (respects ZDOTDIR when set)
get_zsh_rc_file() {
    if [[ -n "${ZDOTDIR:-}" ]]; then
        if [[ ! -d "$ZDOTDIR" ]]; then
            error "ZDOTDIR이 설정되어 있지만 존재하지 않습니다: $ZDOTDIR"
        fi
        local rc_file="$ZDOTDIR/.zshrc"
        if [[ -e "$rc_file" ]] && [[ ! -w "$rc_file" ]]; then
            error "ZDOTDIR이 설정되어 있지만 rc 파일에 쓰기 권한이 없습니다: $rc_file"
        fi
        echo "$rc_file"
        return 0
    fi
    echo "$HOME/.zshrc"
}

# Get the RC file for a given shell
get_rc_file() {
    local shell_name="$1"
    case "$shell_name" in
        bash)
            echo "$HOME/.bashrc"
            ;;
        zsh)
            get_zsh_rc_file
            ;;
        fish)
            echo "$HOME/.config/fish/config.fish"
            ;;
        *)
            echo ""
            ;;
    esac
}

# Backup existing codex aliases if present
backup_existing_aliases() {
    local rc_file="$1"
    
    if [[ ! -f "$rc_file" ]]; then
        return 0
    fi
    
    local existing_aliases=""
    local codex_alias
    local resume_alias
    codex_alias=$(grep "^alias codex=" "$rc_file" 2>/dev/null | grep -v "$MARKER" || true)
    resume_alias=$(grep "^alias codex-resume=" "$rc_file" 2>/dev/null | grep -v "$MARKER" || true)
    
    if [[ -n "$codex_alias" ]]; then
        existing_aliases+="$codex_alias"$'\n'
    fi
    if [[ -n "$resume_alias" ]]; then
        existing_aliases+="$resume_alias"$'\n'
    fi
    
    if [[ -n "$existing_aliases" ]]; then
        warn "$rc_file 에 기존 codex alias 항목을 찾았습니다"
        echo "$existing_aliases" >> "$BACKUP_FILE"
        info "$BACKUP_FILE 에 백업했습니다"
        
        local temp_file
        temp_file=$(mktemp)
        grep -v "^alias codex=" "$rc_file" | grep -v "^alias codex-resume=" > "$temp_file" || true
        mv "$temp_file" "$rc_file"
    fi
}

# Add our alias to the RC file
add_alias() {
    local rc_file="$1"
    local shell_name="$2"
    
    # Create RC file if it doesn't exist
    if [[ ! -f "$rc_file" ]]; then
        touch "$rc_file"
    fi
    
    # Check if our alias already exists
    if grep -q "$MARKER" "$rc_file" 2>/dev/null; then
        info "$rc_file 에 alias가 이미 설정되어 있습니다"
        return 0
    fi
    
    # Backup existing aliases
    backup_existing_aliases "$rc_file"
    
    # Add our alias
    echo "" >> "$rc_file"
    
    if [[ "$shell_name" == "fish" ]]; then
        # Fish uses different alias syntax
        echo "alias codex '$WRAPPER_PATH'  $MARKER" >> "$rc_file"
        echo "alias codex-resume '$WRAPPER_PATH resume'  $MARKER" >> "$rc_file"
    else
        # Bash/Zsh syntax
        echo "alias codex='$WRAPPER_PATH'  $MARKER" >> "$rc_file"
        echo "alias codex-resume='$WRAPPER_PATH resume'  $MARKER" >> "$rc_file"
    fi
    
    info "$rc_file 에 alias를 추가했습니다"
}

# Ensure bash login shells load ~/.bashrc
ensure_bashrc_sourced() {
    local bash_profile="$HOME/.bash_profile"
    local bashrc="$HOME/.bashrc"

    if [[ ! -f "$bash_profile" ]]; then
        touch "$bash_profile"
    fi

    if grep -q "$SOURCE_MARKER" "$bash_profile" 2>/dev/null; then
        return 0
    fi

    echo "" >> "$bash_profile"
    echo "$SOURCE_MARKER" >> "$bash_profile"
    echo "if [ -f \"$bashrc\" ]; then" >> "$bash_profile"
    echo "  . \"$bashrc\"" >> "$bash_profile"
    echo "fi" >> "$bash_profile"
}

# Build the project
build_project() {
    step "Node.js 의존성 설치 중..."
    (cd "$SCRIPT_DIR" && npm install) || error "의존성 설치 실패"
    
    step "TypeScript 프로젝트 빌드 중..."
    (cd "$SCRIPT_DIR" && npm run build) || error "프로젝트 빌드 실패"
    
    info "빌드 완료"
}

# Make wrapper executable
setup_wrapper() {
    step "래퍼 스크립트 설정 중..."
    chmod +x "$WRAPPER_PATH"
    if [[ -f "$SCRIPT_DIR/bin/codex-hud-resize" ]]; then
        chmod +x "$SCRIPT_DIR/bin/codex-hud-resize"
    fi
    info "래퍼 실행 권한 설정 완료"
}

# Main installation
main() {
    header "Codex HUD 설치 프로그램"
    
    # Check dependencies
    check_dependencies
    
    # Build project
    build_project
    
    # Setup wrapper
    setup_wrapper
    
    # Detect shell and configure aliases for bash and zsh
    local shell_name
    shell_name=$(detect_shell)
    step "감지된 셸: $shell_name"
    
    local bash_rc="$HOME/.bashrc"
    local bash_profile="$HOME/.bash_profile"
    local zsh_rc
    zsh_rc=$(get_zsh_rc_file)
    
    step "$bash_rc 에 alias 설정 중..."
    add_alias "$bash_rc" "bash"

    step "bash 로그인 셸에서 $bash_rc 로드 설정 중..."
    ensure_bashrc_sourced

    if [[ -f "$bash_profile" ]]; then
        step "$bash_profile 에 alias 설정 중..."
        add_alias "$bash_profile" "bash"
    fi
    
    step "$zsh_rc 에 alias 설정 중..."
    add_alias "$zsh_rc" "zsh"
    
    header "설치 완료!"
    echo "codex-hud 사용을 시작하려면:"
    echo ""
    echo "  1. 새 터미널을 열거나"
    echo "  2. 실행: ${CYAN}source $bash_rc${NC} (bash)"
    echo "     또는: ${CYAN}source $zsh_rc${NC} (zsh)"
    echo ""
    echo "${GREEN}codex${NC} 를 입력하면 HUD와 함께 Codex가 시작됩니다."
    echo "${GREEN}codex-resume${NC} 를 사용하면 HUD 래퍼로 재개할 수 있습니다."
    echo ""
    echo "설정 옵션:"
    echo "  ${CYAN}CODEX_HUD_POSITION=top${NC}    - HUD를 상단에 표시"
    echo "  ${CYAN}CODEX_HUD_HEIGHT=5${NC}       - HUD 패널 높이 증가"
    echo ""
    echo "제거: ${YELLOW}./uninstall.sh${NC}"
}

# Run main
main "$@"
