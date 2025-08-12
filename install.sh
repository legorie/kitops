#!/usr/bin/env bash

set -e

# curl -fsSL https://raw.githubusercontent.com/kitops-ml/kitops/main/install.sh | bash

# Print error message and exit
die() {
    echo "Error: $1" >&2
    exit 1
}

# Detect the operating system
detect_os() {
    case "$(uname -s)" in
        Linux*)     echo "linux";;
        Darwin*)    echo "darwin";;
        MINGW*|MSYS*|CYGWIN*) echo "windows";;
        *)         die "Unsupported operating system: $(uname -s)";;
    esac
}

# Detect the architecture
detect_arch() {
    local arch
    arch="$(uname -m)"
    case "$arch" in
        x86_64)     echo "x86_64";;
        amd64)      echo "x86_64";;
        i686|i386)  echo "i386";;
        arm64)      echo "arm64";;
        aarch64)    echo "arm64";;
        *)          die "Unsupported architecture: $arch";;
    esac
}

# Get the latest release version from GitHub
get_latest_version() {
    local latest_release
    latest_release=$(curl -sL https://api.github.com/repos/kitops-ml/kitops/releases/latest | grep '"tag_name":' | cut -d'"' -f4)
    if [ -z "$latest_release" ]; then
        die "Failed to get latest release version"
    fi
    echo "$latest_release"
}

# Download a file with proper error handling
download() {
    local url="$1"
    local output="$2"
    echo "Downloading $url..."
    if ! curl -sL --fail "$url" -o "$output"; then
        die "Failed to download $url"
    fi
}

# Verify SHA256 checksum
verify_checksum() {
    local file="$1"
    local checksums="$2"
    local expected
    local actual
    
    expected=$(grep "${file##*/}" "$checksums" | cut -d' ' -f1)
    if [ -z "$expected" ]; then
        die "Checksum not found for ${file##*/}"
    fi
    
    if command -v sha256sum >/dev/null 2>&1; then
        actual=$(sha256sum "$file" | cut -d' ' -f1)
    elif command -v shasum >/dev/null 2>&1; then
        actual=$(shasum -a 256 "$file" | cut -d' ' -f1)
    else
        die "Neither sha256sum nor shasum command found"
    fi
    
    if [ "$actual" != "$expected" ]; then
        die "Checksum verification failed"
    fi
    echo "Checksum verification passed"
}

check_windows_deps() {
    if ! command -v unzip >/dev/null 2>&1; then
        die "unzip is required but not installed. Please install unzip first."
    fi
}

main() {
    local os
    local arch
    local version
    local tmp_dir
    local binary_name
    local binary_exe
    local install_dir="/usr/local/bin"
    
    # Check Windows dependencies if needed
    if [ "$os" = "windows" ]; then
        check_windows_deps
    fi
    
    # Detect system information
    os=$(detect_os)
    arch=$(detect_arch)
    version=$(get_latest_version)
    
    echo "Detected OS: $os"
    echo "Detected architecture: $arch"
    echo "Latest version: $version"
    
    # Create temporary directory
    tmp_dir=$(mktemp -d)
    trap 'rm -rf "$tmp_dir"' EXIT
    
    # Set binary name and archive name based on OS
    if [ "$os" = "windows" ]; then
        binary_name="kitops-${os}-${arch}.zip"
        binary_exe="kit.exe"
    else
        binary_name="kitops-${os}-${arch}.tar.gz"
        binary_exe="kit"
    fi
    checksums_name="kitops_${version}_checksums.txt"
    
    # Download binary and checksums
    download "https://github.com/kitops-ml/kitops/releases/download/${version}/${binary_name}" "$tmp_dir/${binary_name}"
    
    # Extract the archive
    if [ "$os" = "windows" ]; then
        unzip "$tmp_dir/${binary_name}" -d "$tmp_dir"
    else
        tar -xzf "$tmp_dir/${binary_name}" -C "$tmp_dir"
    fi
    
    # Download checksums
    download "https://github.com/kitops-ml/kitops/releases/download/${version}/${checksums_name}" "$tmp_dir/${checksums_name}"
    
    # Verify checksum
    verify_checksum "$tmp_dir/${binary_name}" "$tmp_dir/${checksums_name}"
    
    if [ "$os" = "windows" ]; then
        # Windows installation path
        install_dir="$USERPROFILE/AppData/Local/Microsoft/WindowsApps"
        echo "Installing to $install_dir/${binary_exe}..."
        if [ ! -d "$install_dir" ]; then
            mkdir -p "$install_dir"
        fi
        mv "$tmp_dir/${binary_exe}" "$install_dir/${binary_exe}"
        echo "Added kit to Windows PATH at: $install_dir"
    else
        # Make binary executable for Unix systems
        chmod +x "$tmp_dir/${binary_exe}"
        
        # Install binary
        echo "Installing to $install_dir/${binary_exe}..."
        if [ ! -w "$install_dir" ]; then
            echo "Escalating privileges to install to $install_dir"
            sudo mv "$tmp_dir/${binary_exe}" "$install_dir/${binary_exe}"
        else
            mv "$tmp_dir/${binary_exe}" "$install_dir/${binary_exe}"
        fi
    fi
    
    echo "Installation complete! You can now use 'kit' command."
    echo "Run 'kit --help' to get started."
    
    # Setup shell completion if possible
    # if [ -d "/etc/bash_completion.d" ] && [ -w "/etc/bash_completion.d" ]; then
    #     echo "Setting up bash completion..."
    #     kit completion bash > "/etc/bash_completion.d/kit"
    # elif [ -d "/usr/local/etc/bash_completion.d" ] && [ -w "/usr/local/etc/bash_completion.d" ]; then
    #     echo "Setting up bash completion..."
    #     kit completion bash > "/usr/local/etc/bash_completion.d/kit"
    # fi
}

main "$@"
