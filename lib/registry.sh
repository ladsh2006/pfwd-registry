# shellcheck shell=bash

pfwd_registry_path() {
  if [[ -n "${PFWD_REGISTRY:-}" ]]; then
    printf '%s\n' "$PFWD_REGISTRY"
    return
  fi
  local base="${XDG_CONFIG_HOME:-$HOME/.config}"
  printf '%s/pfwd/registry.json\n' "$base"
}

pfwd_ensure_registry() {
  local file=$1
  local dir
  dir=$(dirname "$file")
  mkdir -p "$dir"
  if [[ ! -f $file ]]; then
    cat > "$file" <<'JSON'
{
  "forwards": []
}
JSON
  fi
}

pfwd_entries() {
  local file=$1
  [[ -f $file ]] || return 0
  awk -F '"' '/"name":"/ { print $4 "|" $8 "|" $12 "|" $16 }' "$file"
}

pfwd_validate_name() {
  [[ $1 =~ ^[A-Za-z0-9_-]+$ ]] || { printf 'invalid name: %s\n' "$1" >&2; return 1; }
}

pfwd_validate_port() {
  local value=$1
  [[ $value =~ ^[0-9]+$ ]] || { printf 'invalid port: %s\n' "$value" >&2; return 1; }
  (( value >= 1 && value <= 65535 )) || { printf 'port out of range: %s\n' "$value" >&2; return 1; }
}

pfwd_validate_host() {
  [[ $1 =~ ^[A-Za-z0-9._:-]+$ ]] || { printf 'invalid host: %s\n' "$1" >&2; return 1; }
}

pfwd_name_exists() {
  local file=$1 name=$2
  pfwd_entries "$file" | awk -F '|' -v n="$name" '$1 == n { found = 1 } END { exit !found }'
}

pfwd_port_exists() {
  local file=$1 port=$2
  pfwd_entries "$file" | awk -F '|' -v p="$port" '$2 == p { found = 1 } END { exit !found }'
}

pfwd_write_registry() {
  local file=$1 data=$2
  local dir tmp
  local name local_port remote_host remote_port first=1
  dir=$(dirname "$file")
  mkdir -p "$dir"
  tmp=$(mktemp "${dir}/.registry.XXXXXX")
  {
    printf '{\n'
    printf '  "forwards": [\n'
    while IFS='|' read -r name local_port remote_host remote_port; do
      if (( first )); then
        first=0
      else
        printf ',\n'
      fi
      printf '    {"name":"%s","local_port":%s,"remote_host":"%s","remote_port":%s}' "$name" "$local_port" "$remote_host" "$remote_port"
    done < "$data"
    if (( first == 0 )); then
      printf '\n'
    fi
    printf '  ]\n'
    printf '}\n'
  } > "$tmp"
  mv "$tmp" "$file"
}

pfwd_add() {
  local file=$1 name=$2 local_port=$3 remote_host=$4 remote_port=$5
  pfwd_validate_name "$name" || return 1
  pfwd_validate_port "$local_port" || return 1
  pfwd_validate_host "$remote_host" || return 1
  pfwd_validate_port "$remote_port" || return 1
  pfwd_ensure_registry "$file"
  if pfwd_name_exists "$file" "$name"; then
    printf 'name already exists: %s\n' "$name" >&2
    return 1
  fi
  if pfwd_port_exists "$file" "$local_port"; then
    printf 'local port already registered: %s\n' "$local_port" >&2
    return 1
  fi
  local tmp
  tmp=$(mktemp)
  pfwd_entries "$file" > "$tmp"
  printf '%s|%s|%s|%s\n' "$name" "$local_port" "$remote_host" "$remote_port" >> "$tmp"
  pfwd_write_registry "$file" "$tmp"
  rm -f "$tmp"
  printf 'added %s -> %s:%s\n' "$name" "$remote_host" "$remote_port"
}

pfwd_remove() {
  local file=$1 name=$2 tmp filtered
  pfwd_ensure_registry "$file"
  if ! pfwd_name_exists "$file" "$name"; then
    printf 'name not found: %s\n' "$name" >&2
    return 1
  fi
  tmp=$(mktemp)
  filtered=$(mktemp)
  pfwd_entries "$file" > "$tmp"
  awk -F '|' -v n="$name" '$1 != n' "$tmp" > "$filtered"
  pfwd_write_registry "$file" "$filtered"
  rm -f "$tmp" "$filtered"
  printf 'removed %s\n' "$name"
}

pfwd_list() {
  local file=$1 entries
  pfwd_ensure_registry "$file"
  entries=$(pfwd_entries "$file")
  if [[ -z $entries ]]; then
    printf 'no forwards registered\n'
    return 0
  fi
  printf '%-16s %6s %-20s %6s\n' NAME LOCAL HOST REMOTE
  while IFS='|' read -r name local_port remote_host remote_port; do
    printf '%-16s %6s %-20s %6s\n' "$name" "$local_port" "$remote_host" "$remote_port"
  done <<< "$entries"
}

pfwd_check() {
  local file=$1 entries
  pfwd_ensure_registry "$file"
  entries=$(pfwd_entries "$file")
  if [[ -z $entries ]]; then
    printf 'registry ok: 0 forwards\n'
    return 0
  fi
  printf '%s\n' "$entries" | awk -F '|' '
    {
      if ($1 !~ /^[A-Za-z0-9_-]+$/) { print "invalid name: " $1 > "/dev/stderr"; bad = 1 }
      if ($2 !~ /^[0-9]+$/ || $2 < 1 || $2 > 65535) { print "invalid local port: " $2 > "/dev/stderr"; bad = 1 }
      if ($3 !~ /^[A-Za-z0-9._:-]+$/) { print "invalid host: " $3 > "/dev/stderr"; bad = 1 }
      if ($4 !~ /^[0-9]+$/ || $4 < 1 || $4 > 65535) { print "invalid remote port: " $4 > "/dev/stderr"; bad = 1 }
      if (seen_name[$1]++) { print "duplicate name: " $1 > "/dev/stderr"; bad = 1 }
      if (seen_port[$2]++) { print "duplicate local port: " $2 > "/dev/stderr"; bad = 1 }
    }
    END { exit bad ? 1 : 0 }
  '
  printf 'registry ok: %s forwards\n' "$(printf '%s\n' "$entries" | wc -l | tr -d ' ')"
}
