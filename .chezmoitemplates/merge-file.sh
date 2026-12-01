# merge_file PATH SEED COMMAND...: seed PATH with SEED when missing or empty,
# run COMMAND on PATH's content (stdin), and replace PATH only when the output
# differs, preserving mode and symlinks. The temp file sits beside the target,
# so the replacement is an atomic rename.
merge_file() {
    local path=$1 seed=$2 target tmp
    shift 2
    target=$path
    if [ -L "$path" ]; then
        target=$(readlink -f "$path")
    fi
    mkdir -p "$(dirname "$target")"
    [ -s "$target" ] || printf '%s' "$seed" >"$target"
    tmp=$(mktemp "$target.XXXXXX")
    if ! "$@" <"$target" >"$tmp"; then
        rm -f "$tmp"
        return 1
    fi
    if ! cmp -s "$tmp" "$target"; then
        chmod --reference="$target" "$tmp"
        if ! mv -f "$tmp" "$target"; then
            rm -f "$tmp"
            return 1
        fi
    else
        rm -f "$tmp"
    fi
}
