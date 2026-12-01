# Shared by apply.sh and hooks/clippy.sh. Source with `lints=<this directory>`.

# The lints of lints.toml as `name = "level"` lines; its [tables] only group them by guide.
jrr_lints() { grep -E '^[a-z0-9_]+ = "[a-z]+"$' "$lints/lints.toml"; }

# The clippy.toml settings of clippy.toml.
jrr_settings() { grep -E '^[a-z0-9-]+ = ' "$lints/clippy.toml"; }

# The table a Cargo manifest sets Clippy lints in.
lint_table() { if grep -q '^\[workspace\]' "$1"; then echo workspace.lints.clippy; else echo lints.clippy; fi; }

# The keys set in table $2 of the TOML file $1, or before its first table when $2 is empty.
table_keys() {
  [ -e "$1" ] || return 0
  awk -v want="$2" '
    BEGIN { inside = (want == "") }
    /^[[:space:]]*\[/ { t = $0; sub(/^[[:space:]]*/, "", t); sub(/[[:space:]]*(#.*)?$/, "", t); inside = (t == "[" want "]"); next }
    inside && match($0, /^[[:space:]]*[A-Za-z0-9_-]+[[:space:]]*=/) { k = substr($0, 1, RLENGTH - 1); gsub(/[[:space:]]/, "", k); print k }
  ' "$1"
}

# The `key = value` lines on stdin whose key table $2 of file $1 does not set.
missing() {
  JRR_KEYS=$(table_keys "$1" "$2") awk '
    BEGIN { n = split(ENVIRON["JRR_KEYS"], k, "\n"); for (i = 1; i <= n; i++) set[k[i]] = 1 }
    !(substr($0, 1, index($0, " ") - 1) in set)
  '
}
