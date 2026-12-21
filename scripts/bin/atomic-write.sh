atomic_write() {
  local dest="$1"; shift
  [[ "${1:-}" == "--" ]] && shift
  (( $# )) || { echo "usage: atomic_write FILE -- CMD [ARGS...]" >&2; return 2; }
  local tmp; tmp="$(mktemp "$(dirname "$dest")/.$(basename "$dest").XXXXXX")" || return
  if "$@" > "$tmp"; then
    chmod 644 "$tmp" && mv -f "$tmp" "$dest"
  else
    local rc=$?; rm -f "$tmp"; return "$rc"
  fi
}