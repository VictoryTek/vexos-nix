# just/ai.just — AI assistant (vexos-ai) — also VexPortal's AI Assistant page controls.
# Imported by the root justfile; recipe names share one namespace.

# Requires the ai feature: just feature enable ai
# Open your AI assistant (Claude Code) in /etc/nixos.
[group('AI Assistant')]
[doc('Open your AI assistant (Claude Code) in /etc/nixos')]
agent: _require-ai
    @vexos-ai

# No argument: failed units and this boot's errors. A unit name: that service.
# "rebuild": reproduce a failed rebuild with a dry-build. Read-only.
# Have your AI assistant explain a problem: just diagnose [unit|rebuild]
[group('AI Assistant')]
[doc("Have your AI assistant explain a problem (a unit name, or 'rebuild')")]
[arg('target', pattern='|[A-Za-z0-9][A-Za-z0-9@._:-]*', help='a systemd unit, or rebuild')]
diagnose target="": _require-ai
    @vexos-ai diagnose {{ if target == "" { "" } else { quote(target) } }}

# The ai-* recipes are VexPortal's AI Assistant page controls; each wraps a
# non-interactive vexos-ai command (github:VictoryTek/vexos-ai docs/contract.md).
# Choose your AI assistant: just ai-pick [claude]
[group('AI Assistant')]
[doc('Choose your AI assistant (claude)')]
ai-pick agent="": _require-ai
    @vexos-ai pick {{quote(agent)}}

# Mute, unmute or list crash notifications: just ai-crash-mute [name] [off]
[group('AI Assistant')]
[doc('Mute, unmute or list crash notifications')]
ai-crash-mute name="" state="": _require-ai
    @vexos-ai crash-mute {{quote(name)}} {{quote(state)}}

# Repo checkout only: refresh files/agent-skills from github.com/mattpocock/skills
# (skills/engineering and skills/productivity). Adds new skills, replaces changed
# ones, deletes ones upstream dropped, and records the commit. Commits nothing:
# review the diff, then stage new folders before rebuilding (git+file flake).
# Private: a maintainer tool, not a VexPortal control.
[private]
skills-update:
    #!/usr/bin/env bash
    set -euo pipefail
    repo="{{justfile_directory()}}"
    dest="$repo/files/agent-skills"
    up="$dest/.upstream/mattpocock-skills"
    if [ ! -f "$up/UPSTREAM.md" ]; then
        echo "error: $up/UPSTREAM.md not found — run this in the vexos-nix repo checkout." >&2
        exit 1
    fi
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    git clone --quiet --depth 1 https://github.com/mattpocock/skills "$tmp/src"
    new=$(git -C "$tmp/src" rev-parse HEAD)
    date=$(git -C "$tmp/src" log -1 --format=%cs)
    old=$(grep -oP '^- Commit: `\K[0-9a-f]{40}' "$up/UPSTREAM.md")
    if [ "$new" = "$old" ]; then
        echo "Already at mattpocock/skills ${new:0:7}."
        exit 0
    fi

    declare -A src=()
    shopt -s nullglob
    for f in "$tmp"/src/skills/{engineering,productivity}/*/SKILL.md; do
        d=$(dirname "$f"); src[$(basename "$d")]=$d
    done
    if [ "${#src[@]}" -eq 0 ]; then
        echo "error: no skills found under skills/engineering or skills/productivity upstream." >&2
        exit 1
    fi
    # A new upstream name must not overwrite one of this repo's own skills.
    clash=()
    for n in "${!src[@]}"; do
        if [ -e "$dest/$n" ] && ! grep -qx "$n" "$up/skills.txt"; then clash+=("$n"); fi
    done
    if [ "${#clash[@]}" -gt 0 ]; then
        echo "error: upstream skill name(s) already used by a local skill: ${clash[*]}" >&2
        exit 1
    fi

    removed=()
    while read -r n; do
        [ -n "$n" ] || continue
        if [ -z "${src[$n]:-}" ]; then rm -rf -- "${dest:?}/$n"; removed+=("$n"); fi
    done < "$up/skills.txt"
    added=()
    for n in "${!src[@]}"; do
        grep -qx "$n" "$up/skills.txt" || added+=("$n")
        rm -rf -- "${dest:?}/$n"
        cp -r -- "${src[$n]}" "$dest/$n"
    done
    printf '%s\n' "${!src[@]}" | sort > "$up/skills.txt"
    cp -- "$tmp/src/LICENSE" "$up/LICENSE"
    sed -i "s|^- Commit: \`[0-9a-f]\{40\}\` ([0-9-]*)|- Commit: \`$new\` ($date)|" "$up/UPSTREAM.md"

    echo "Updated mattpocock/skills ${old:0:7} -> ${new:0:7} ($date)."
    [ "${#added[@]}" -eq 0 ]   || echo "  New:     ${added[*]}"
    [ "${#removed[@]}" -eq 0 ] || echo "  Removed: ${removed[*]}"
    echo ""
    git -C "$repo" status --short -- files/agent-skills
    echo ""
    echo "Review:  git diff -- files/agent-skills"
    echo "Then update the notes in $up/UPSTREAM.md for any new or removed skill,"
    echo "and stage new folders before rebuilding (the flake ignores untracked files)."

# Guard: the AI assistant recipes need the ai feature (vexos-ai on PATH).
[private]
_require-ai:
    @command -v vexos-ai >/dev/null || { echo "The AI assistant is not installed — run: just feature enable ai && just rebuild"; exit 1; }
