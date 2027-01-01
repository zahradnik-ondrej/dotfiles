install_apps() {

  # lunarvim
  # LunarVim 1.4 does not start on current Neovim, so lvim gets its own pinned version.
  printf "lunarvim"
  LVIM_NVIM_VERSION="0.10.4"
  LVIM_NVIM_SHA256="95aaa8e89473f5421114f2787c13ae0ec6e11ebbd1a13a1bd6fcf63420f8073f"
  LVIM_NVIM_DIR="$HOME/.local/opt/nvim-$LVIM_NVIM_VERSION"
  if [ ! -x "$LVIM_NVIM_DIR/bin/nvim" ]; then
    LVIM_NVIM_TAR=$(mktemp)
    curl -fsSL -o "$LVIM_NVIM_TAR" "https://github.com/neovim/neovim/releases/download/v$LVIM_NVIM_VERSION/nvim-linux-x86_64.tar.gz" &&
      echo "$LVIM_NVIM_SHA256  $LVIM_NVIM_TAR" | sha256sum -c --quiet &&
      mkdir -p "$LVIM_NVIM_DIR" &&
      tar xzf "$LVIM_NVIM_TAR" -C "$LVIM_NVIM_DIR" --strip-components=1
    rm -f "$LVIM_NVIM_TAR"
  fi
  if ! command -v lvim &> /dev/null; then
    PATH="$LVIM_NVIM_DIR/bin:$PATH" LV_BRANCH='release-1.4/neovim-0.9' bash <(curl -s https://raw.githubusercontent.com/LunarVim/LunarVim/release-1.4/neovim-0.9/utils/installer/install.sh) <<< $'n\nn\nn'
    echo
  fi
  if [ -x "$LVIM_NVIM_DIR/bin/nvim" ] && [ -f "$HOME/.local/bin/lvim" ]; then
    sed -i "s|^exec -a \"\$NVIM_APPNAME\" nvim |exec -a \"\$NVIM_APPNAME\" \"$LVIM_NVIM_DIR/bin/nvim\" |" "$HOME/.local/bin/lvim"
  fi
  status command -v lvim

  # tpm
  printf "tpm"
  clone_repo "https://github.com/tmux-plugins/tpm" "$HOME/.tmux/plugins/tpm"
  status test -d "$HOME/.tmux/plugins/tpm"

  # vim-tmux-cycle
  printf "vim-tmux-cycle"
  VIM_TMUX_CYCLE_REPO_PATH="$HOME/.vim-tmux-cycle"
  VIM_TMUX_CYCLE_BIN_PATH="/usr/local/bin"
  clone_repo "https://github.com/slarwise/vim-tmux-cycle" "$VIM_TMUX_CYCLE_REPO_PATH"
  sudo install -m 755 -o root -g root "$VIM_TMUX_CYCLE_REPO_PATH/vim-tmux-cycle" "$VIM_TMUX_CYCLE_BIN_PATH/"
  status test -x "$VIM_TMUX_CYCLE_BIN_PATH/vim-tmux-cycle"

}
