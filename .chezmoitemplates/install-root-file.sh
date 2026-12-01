# install_root_file PATH MODE CONTENT [COMMAND...]: make PATH a root-owned file
# holding CONTENT with MODE, staging atomically and writing only when content,
# ownership, mode, or file type differs, then run COMMAND, if given, on a real
# change. Reads a world-readable file without sudo.
install_root_file() {
    local path=$1 mode=$2 content=$3 current meta stage dir
    shift 3
    if [ -f "$path" ] && [ ! -L "$path" ]; then
        meta=$(stat -c '%u:%g:%a' "$path" 2>/dev/null) || meta=
        if [ -r "$path" ]; then
            current=$(cat "$path")
        else
            current=$(sudo cat "$path" 2>/dev/null) || current=
        fi
        if [ "$current" = "$content" ] && [ "$meta" = "0:0:${mode#0}" ]; then
            return 0
        fi
    fi
    # Create only: install -d would reset an existing directory's mode.
    dir=$(dirname "$path")
    [ -d "$dir" ] || sudo install -d -o root -g root -m 755 "$dir" || return 1
    stage=$(sudo mktemp "$path.new.XXXXXX")
    if ! printf '%s\n' "$content" | sudo tee "$stage" >/dev/null ||
        ! sudo chown root:root "$stage" ||
        ! sudo chmod "$mode" "$stage" ||
        ! sudo mv -Tf "$stage" "$path"; then
        sudo rm -f -- "$stage" || true
        return 1
    fi
    if [ $# -gt 0 ]; then "$@"; fi
}
