#!/usr/bin/env bash
set -euo pipefail

if ! command -v ssh-keygen >/dev/null 2>&1; then
  echo "Error: ssh-keygen is not installed or not in PATH." >&2
  exit 1
fi

requested_type=""
key_path=""
comment=""
force_overwrite=0
key_type=""
extra_args=()
default_file=""
script_name="$(basename "$0")"
tmp_private=""
tmp_public=""

cleanup() {
  local exit_code=$?
  [[ -n "$tmp_private" ]] && rm -f "$tmp_private"
  [[ -n "$tmp_public" ]] && rm -f "$tmp_public"
  exit "$exit_code"
}
trap cleanup EXIT

usage() {
  cat <<EOF
Usage: $script_name [-t ed25519|ecdsa|rsa] [-f path] [-C comment] [-y] [type]

Options:
  -t, --type     Key type: ed25519, ecdsa (521-bit), or rsa (4096-bit)
  -f, --file     Output private key path
  -C, --comment  Key comment (default: user@hostname)
  -y, --yes      Overwrite existing key without prompting
  -h, --help     Show this help message
EOF
}

parse_positional() {
  if [[ -z "$requested_type" ]]; then
    requested_type="$1"
  else
    echo "Error: unexpected argument '$1'." >&2
    usage >&2
    exit 1
  fi
}

end_of_opts=0
while [[ $# -gt 0 ]]; do
  if [[ "$end_of_opts" -eq 1 ]]; then
    parse_positional "$1"
    shift
    continue
  fi

  case "$1" in
    -t|--type)
      [[ $# -ge 2 ]] || { echo "Error: $1 requires an argument." >&2; exit 1; }
      requested_type="$2"
      shift 2
      ;;
    -f|--file)
      [[ $# -ge 2 ]] || { echo "Error: $1 requires an argument." >&2; exit 1; }
      key_path="$2"
      shift 2
      ;;
    -C|--comment)
      [[ $# -ge 2 ]] || { echo "Error: $1 requires an argument." >&2; exit 1; }
      comment="$2"
      shift 2
      ;;
    -y|--yes)
      force_overwrite=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    --)
      end_of_opts=1
      shift
      ;;
    -*)
      echo "Error: unknown option '$1'." >&2
      usage >&2
      exit 1
      ;;
    *)
      parse_positional "$1"
      shift
      ;;
  esac
done

configure_type() {
  case "$1" in
    ed25519)
      key_type="ed25519"
      extra_args=()
      default_file="$HOME/.ssh/id_ed25519"
      ;;
    ecdsa)
      key_type="ecdsa"
      extra_args=(-b 521)
      default_file="$HOME/.ssh/id_ecdsa"
      ;;
    rsa)
      key_type="rsa"
      extra_args=(-b 4096)
      default_file="$HOME/.ssh/id_rsa"
      ;;
    *)
      return 1
      ;;
  esac
}

if [[ -n "$requested_type" ]]; then
  if ! configure_type "$requested_type"; then
    echo "Error: unsupported key type '$requested_type'. Use ed25519, ecdsa, or rsa." >&2
    exit 1
  fi
else
  echo "Select SSH key type:" >&2
  PS3="Enter choice (1-4): "
  options=("ed25519 (recommended)" "ecdsa" "rsa (4096-bit)" "Quit")

  select opt in "${options[@]}"; do
    case "${REPLY:-}" in
      1) configure_type "ed25519" && break ;;
      2) configure_type "ecdsa" && break ;;
      3) configure_type "rsa" && break ;;
      4) echo "Aborted."; exit 0 ;;
      *)
        if [[ -z "${REPLY:-}" ]]; then
          echo "Error: no input received." >&2
          exit 1
        fi
        echo "Invalid selection. Please enter 1, 2, 3, or 4." >&2
        ;;
    esac
  done
fi

[[ -n "$key_type" ]] || { echo "Error: key type was not configured." >&2; exit 1; }

if [[ -z "$key_path" ]]; then
  if ! read -r -p "Output key path [$default_file]: " key_path; then
    echo ""
    echo "Aborted."
    exit 1
  fi
  key_path="${key_path:-$default_file}"
fi

# Expand ~ or ~/... to $HOME
if [[ "$key_path" == "~" ]]; then
  key_path="$HOME"
elif [[ "$key_path" == "~/"* ]]; then
  key_path="$HOME/${key_path#~/}"
fi

# Reject trailing slashes or existing directories
if [[ "$key_path" == */ || -d "$key_path" ]]; then
  echo "Error: output path '$key_path' cannot be a directory or end with '/'." >&2
  exit 1
fi

if [[ -e "$key_path" || -e "${key_path}.pub" ]]; then
  if [[ "$force_overwrite" -ne 1 ]]; then
    if ! read -r -p "Key already exists at '$key_path'. Type 'yes' to overwrite: " overwrite; then
      echo ""
      echo "Aborted without overwriting existing key."
      exit 1
    fi
    case "$overwrite" in
      yes|YES|Yes) ;;
      *)
        echo "Aborted without overwriting existing key."
        exit 1
        ;;
    esac
  fi
fi

if [[ -z "$comment" ]]; then
  current_user="${USER:-$(id -un)}"
  host_name="${HOSTNAME:-$(command -v hostname >/dev/null 2>&1 && hostname || uname -n)}"
  default_comment="${current_user}@${host_name}"
  if ! read -r -p "Key comment [$default_comment]: " comment; then
    echo ""
    echo "Aborted."
    exit 1
  fi
  comment="${comment:-$default_comment}"
fi

# Create target directory (and ~/.ssh if needed) only after validation and prompts succeed
target_dir="$(dirname "$key_path")"
if [[ "$target_dir" == "$HOME/.ssh" ]]; then
  mkdir -p "$HOME/.ssh"
  chmod 700 "$HOME/.ssh"
else
  mkdir -p "$target_dir"
fi

# Generate into a temporary path first so existing keys stay intact on failure or Ctrl+C
tmp_base="$(mktemp "${target_dir}/.tmp_ssh_key.XXXXXX")"
rm -f "$tmp_base"
tmp_private="$tmp_base"
tmp_public="${tmp_base}.pub"

ssh-keygen -t "$key_type" ${extra_args[@]+"${extra_args[@]}"} -C "$comment" -f "$tmp_private"

chmod 600 "$tmp_private"
chmod 644 "$tmp_public"
mv -f "$tmp_private" "$key_path"
mv -f "$tmp_public" "${key_path}.pub"
tmp_private=""
tmp_public=""

echo ""
echo "Generated public key:"
cat "${key_path}.pub"
