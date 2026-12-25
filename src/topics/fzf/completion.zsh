# fzf (with fd behind it) for finding files, zoxide for jumping between folders.
# Named completion.zsh so it loads after compinit and after prezto's editor
# module, which resets every key binding. Does nothing for a missing tool.

# Debian and Ubuntu call fd "fdfind". Values already set (in ~/.localrc) win.
fzf_fd=${commands[fd]:-${commands[fdfind]}}
if [[ -n "$fzf_fd" ]]; then
  : ${FZF_DEFAULT_COMMAND="${fzf_fd:t} --type f --hidden --exclude .git"}
  : ${FZF_CTRL_T_COMMAND=$FZF_DEFAULT_COMMAND}
  : ${FZF_ALT_C_COMMAND="${fzf_fd:t} --type d --hidden --exclude .git"}
  export FZF_DEFAULT_COMMAND FZF_CTRL_T_COMMAND FZF_ALT_C_COMMAND
fi
unset fzf_fd

if (( $+commands[fzf] )); then
  # fzf binds Ctrl-R as well; atuin, loaded before this, keeps it
  fzf_ctrl_r=()
  for fzf_keymap in emacs viins vicmd; do
    fzf_ctrl_r+=("${${(z)$(bindkey -M $fzf_keymap '^R')}[2]}")
  done

  # `fzf --zsh` needs 0.48; older apt packages ship the scripts as files
  if fzf_init="$(fzf --zsh 2> /dev/null)"; then
    eval "$fzf_init"
  else
    source_file /usr/share/doc/fzf/examples/key-bindings.zsh
    source_file /usr/share/doc/fzf/examples/completion.zsh
  fi

  if (( $+commands[atuin] )); then
    for fzf_keymap in emacs viins vicmd; do
      bindkey -M $fzf_keymap '^R' "${fzf_ctrl_r[1]}"
      shift fzf_ctrl_r
    done
  fi
  unset fzf_ctrl_r fzf_keymap fzf_init
fi

# zoxide provides `z` (and `zi` to pick with fzf)
if (( $+commands[zoxide] )); then
  eval "$(zoxide init zsh --cmd z)"
fi
