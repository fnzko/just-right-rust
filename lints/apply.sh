#!/bin/sh
# `symposium just-right-rust lints`: writes the just-right-rust Clippy lints into the Cargo project
# of the current directory, so every `cargo clippy` run (the agent's, the user's, CI's) reports them.
# Lints and settings the project already sets keep their value; only missing ones are added, so
# running it again after lints.toml grows adds the new ones.
set -u
lints=$(cd "$(dirname "$0")" && pwd)
. "$lints/lints.sh"

usage() {
  cat <<'EOF'
Usage: symposium just-right-rust lints

Adds the just-right-rust Clippy lints to the Cargo project in the current directory:
  - a [lints.clippy] table in Cargo.toml, or [workspace.lints.clippy] in a workspace root, plus
    `[lints] workspace = true` in each member that has no [lints] table yet;
  - clippy.toml settings that exempt tests from the panic lints.
Lints and settings already present are left as they are.
EOF
}

case "${1:-}" in
  lints) ;;
  -h|--help|help|"") usage; exit 0 ;;
  *) printf 'unknown command: %s\n\n' "$1" >&2; usage >&2; exit 2 ;;
esac

manifest=$(cargo locate-project --workspace --message-format plain 2>/dev/null) || {
  echo "not inside a Cargo project: no Cargo.toml here or above" >&2
  exit 1
}
root=$(dirname "$manifest")
table=$(lint_table "$manifest")
parent=${table%.clippy}

missing=$(jrr_lints | missing "$manifest" "$table")
count=$(printf '%s\n' "$missing" | grep -c .)

if [ -z "$missing" ]; then
  echo "$manifest: every just-right-rust lint is already set"
elif grep -q "^\[$table\]" "$manifest"; then
  tmp="$manifest.jrr-tmp"
  JRR_ADD="$missing" awk -v header="[$table]" '{ print } $0 == header { print ENVIRON["JRR_ADD"] }' "$manifest" > "$tmp" && mv "$tmp" "$manifest"
  printf '%s: added %s lints to [%s]\n' "$manifest" "$count" "$table"
elif grep -q "^\[$parent\]" "$manifest"; then
  printf '%s has a [%s] table without a [%s] one. Add these lines under its clippy entry by hand:\n%s\n' "$manifest" "$parent" "$table" "$missing" >&2
  exit 1
else
  printf '\n[%s]\n%s\n' "$table" "$missing" >> "$manifest"
  printf '%s: added [%s] with %s lints\n' "$manifest" "$table" "$count"
fi

if [ "$table" = workspace.lints.clippy ]; then
  cargo metadata --no-deps --format-version 1 2>/dev/null \
    | tr ',' '\n' | sed -n 's/^"manifest_path":"\(.*\)"$/\1/p' \
    | while IFS= read -r member; do
        [ "$member" = "$manifest" ] && continue
        if grep -q '^\[lints[].]' "$member"; then
          grep -q '^[[:space:]]*workspace[[:space:]]*=[[:space:]]*true' "$member" \
            || printf '%s sets its own lints, so it does not inherit the workspace ones: move them to the workspace table and set `[lints] workspace = true`\n' "$member" >&2
        else
          printf '\n[lints]\nworkspace = true\n' >> "$member"
          printf '%s: inherits the workspace lints\n' "$member"
        fi
      done
fi

conf="$root/clippy.toml"
[ -e "$conf" ] || [ ! -e "$root/.clippy.toml" ] || conf="$root/.clippy.toml"
settings=$(jrr_settings | missing "$conf" "")
if [ -n "$settings" ]; then
  { printf '%s\n' "$settings"; [ ! -e "$conf" ] || cat "$conf"; } > "$conf.jrr-tmp" && mv "$conf.jrr-tmp" "$conf"
  printf '%s: added %s settings\n' "$conf" "$(printf '%s\n' "$settings" | grep -c .)"
fi
