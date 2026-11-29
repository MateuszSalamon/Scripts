#!/usr/bin/env bash
# Report the system's default monospace font using Fontconfig.
# This is terminal-agnostic, but may differ from a font explicitly set in
# the current terminal application's profile.

set -u

if ! command -v fc-match >/dev/null 2>&1; then
    printf '%s\n' "Fontconfig's fc-match command is required (usually provided by the fontconfig package)." >&2
    exit 1
fi

font=$(fc-match --format '%{family}:style=%{style}\n' monospace 2>/dev/null | head -n 1)
if [[ -z "$font" ]]; then
    printf '%s\n' "Could not determine the system monospace font." >&2
    exit 1
fi

printf 'System default monospace font: %s\n' "$font"
printf '%s\n' "Note: a terminal may override this with a profile-specific font."
