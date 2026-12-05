#!/usr/bin/env bash
# =============================================================================
# preflight.sh — vexos-nix Pre-Push Validation Script
# Project: vexos-nix — Personal NixOS Flake (NixOS 26.05)
# Purpose: Validate flake structure, system closure, git hygiene, and code
#          quality before pushing changes to GitHub.
# Usage:   Run from repository root: bash scripts/preflight.sh
#
# Stages:
#   [0/12]  Nix + jq availability
#   [1/12]  nix flake show (structure validation — safe, low RAM)
#           + ci.yml matrix matches the flake's nixosConfigurations
#   [2/12]  Dry-build current machine variant only (full CI validation handled by GitHub Actions)
#   [3/12]  hardware-configuration.nix not tracked
#   [4/12]  system.stateVersion (all 6 configuration-*.nix files)
#   [5/12]  flake.lock validation (committed, pinned, freshness, inputs follow nixpkgs)
#   [6/12]  Nix formatting
#   [7/12]  Secret scan + world-writable permission guard for modules/server
#   [8/12]  vexos-update package builds (shellcheck runs at build time)
#   [9/12]  shellcheck over scripts/*.sh and scripts/lib/*.sh (installer code)
#   [10/12] Server service name list derives from the option declarations
#   [11/12] justfile: parses, shellcheck over recipes, service tables in sync
#   [12/12] Every host-local /etc/nixos file is in vexos-update's git force-add list
#
# NOTE (Windows users): This script must be made executable on the NixOS host.
#   Option A — chmod:
#     chmod +x scripts/preflight.sh
#   Option B — mark executable in git before committing:
#     git update-index --chmod=+x scripts/preflight.sh
# =============================================================================

set -uo pipefail

# ---------- Color helpers ----------------------------------------------------
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RESET='\033[0m'

pass() { echo -e "${GREEN}✓ PASS${RESET}  $1"; }
fail() { echo -e "${RED}✗ FAIL${RESET}  $1"; }
warn() { echo -e "${YELLOW}⚠ WARN${RESET}  $1"; }

EXIT_CODE=0

# ---------- Header -----------------------------------------------------------
echo ""
echo "========================================================"
echo "  vexos-nix Preflight Validation"
echo "  $(date '+%Y-%m-%d %H:%M:%S')"
echo "========================================================"
echo ""
# ---------- CHECK 0: Nix + jq availability (HARD for nix, WARN for jq) ------
echo "[0/12] Checking for required tools..."
if ! command -v nix &>/dev/null; then
  echo ""
  fail "nix is not installed or not in PATH"
  echo ""
  echo "  Nix is required to run this preflight script."
  echo "  On WSL2 Ubuntu (or any Linux), install Nix via Determinate Systems:"
  echo ""
  echo "    curl --proto '=https' --tlsv1.2 -sSf -L \\"
  echo "      https://install.determinate.systems/nix | sh -s -- install"
  echo ""
  echo "  After installation, restart your terminal or run:"
  echo "    . /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh"
  echo ""
  echo "  GitHub Actions CI runs this check automatically via cachix/install-nix-action."
  echo "  See: .github/workflows/ci.yml"
  echo ""
  exit 1
fi
pass "nix $(nix --version 2>/dev/null | head -1 | sed 's/nix (Nix) //')"

# Check for jq — required for flake.lock validation stages
HAS_JQ=0
if command -v jq &>/dev/null; then
  HAS_JQ=1
  pass "jq $(jq --version 2>/dev/null)"
else
  warn "jq not found — flake.lock pinning and freshness checks will be skipped"
fi
echo ""
# ---------- CHECK 1: flake structure + CI matrix coverage --------------------
echo "[1/12] Validating flake structure..."

echo "  --- 1a: nix flake show (structure validation — safe, low RAM) ---"
# NOTE: nix flake check is FORBIDDEN in this project — it evaluates all 30+
# nixosConfigurations in parallel and exhausts all 32GB of RAM.
# nix flake show is the safe alternative: it lists outputs without evaluating them.
if FLAKE_SHOW_JSON=$(nix flake show --impure --json 2>/dev/null); then
  OUTPUT_COUNT=$(echo "$FLAKE_SHOW_JSON" | jq '.nixosConfigurations | length' 2>/dev/null || echo "unknown")
  pass "nix flake show passed — ${OUTPUT_COUNT} nixosConfigurations listed"
else
  fail "nix flake show failed — flake structure is invalid"
  EXIT_CODE=1
  FLAKE_SHOW_JSON=""
fi
echo ""

echo "  --- 1b: CI matrix matches flake outputs (HARD) ---"
# .github/workflows/ci.yml hardcodes the list of nixosConfigurations it
# evaluates. If an output is renamed in flake.nix and ci.yml is not updated in
# the same commit, CI fails with "does not provide attribute ..." — a breakage
# that only surfaces after a push. This stage catches it locally instead.
#
# Reuses FLAKE_SHOW_JSON from 1a; no extra nix invocation.
#
# Any vexos-* token in ci.yml that is NOT a nixosConfiguration name (e.g. the
# repository name appearing in a path) must be added to CI_TOKEN_IGNORE, or it
# will be reported as a missing config.
CI_WORKFLOW=".github/workflows/ci.yml"
CI_TOKEN_IGNORE='^vexos-nix$'
if ! command -v jq &>/dev/null; then
  warn "Skipping CI matrix check — jq not available"
elif [ ! -f "$CI_WORKFLOW" ]; then
  warn "Skipping CI matrix check — ${CI_WORKFLOW} not found"
elif [ -z "${FLAKE_SHOW_JSON}" ]; then
  warn "Skipping CI matrix check — nix flake show did not succeed"
else
  FLAKE_CONFIGS=$(echo "$FLAKE_SHOW_JSON" \
    | jq -r '.nixosConfigurations // {} | keys[]' 2>/dev/null \
    | LC_ALL=C sort -u)
  CI_CONFIGS=$(grep -oE '\bvexos-[a-z0-9-]+\b' "$CI_WORKFLOW" 2>/dev/null \
    | grep -Ev "$CI_TOKEN_IGNORE" \
    | LC_ALL=C sort -u)

  if [ -z "$FLAKE_CONFIGS" ]; then
    warn "Skipping CI matrix check — could not read nixosConfigurations from flake"
  elif [ -z "$CI_CONFIGS" ]; then
    warn "Skipping CI matrix check — no vexos-* config references found in ${CI_WORKFLOW}"
  else
    # In ci.yml but absent from the flake ⇒ CI is guaranteed to fail.
    CI_MISSING=$(LC_ALL=C comm -23 <(echo "$CI_CONFIGS") <(echo "$FLAKE_CONFIGS"))
    # In the flake but absent from ci.yml ⇒ untested, may be deliberate.
    CI_UNTESTED=$(LC_ALL=C comm -13 <(echo "$CI_CONFIGS") <(echo "$FLAKE_CONFIGS"))

    if [ -n "$CI_MISSING" ]; then
      fail "${CI_WORKFLOW} references nixosConfigurations that do not exist:"
      echo "$CI_MISSING" | sed 's/^/         /'
      echo "         CI will fail on these — update ${CI_WORKFLOW} or flake.nix."
      EXIT_CODE=1
    else
      CI_COUNT=$(echo "$CI_CONFIGS" | wc -l | tr -d ' ')
      pass "All ${CI_COUNT} configs referenced by ci.yml exist in the flake"
    fi

    if [ -n "$CI_UNTESTED" ]; then
      warn "nixosConfigurations not evaluated by ci.yml:"
      echo "$CI_UNTESTED" | sed 's/^/         /'
    else
      pass "Every nixosConfiguration is covered by ci.yml"
    fi
  fi
fi
echo ""

# ---------- CHECK 2: nixos-rebuild dry-build (current variant only) ----------
echo "[2/12] Verifying system closure (dry-build current machine variant)..."
# NOTE: Dry-building all 30 variants in a loop is FORBIDDEN in this project.
# Each evaluation loads a full nixpkgs closure into RAM. Running 30 sequentially
# still risks OOM on a 32GB machine and takes 30+ minutes.
#
# SAFE APPROACH: dry-build only the variant matching the currently running machine.
# Full multi-variant validation is delegated to GitHub Actions CI (see .github/workflows/ci.yml)
# which runs on dedicated infrastructure with sufficient RAM.

DRYBUILD_RAN=0
if [ ! -f /etc/nixos/vexos-variant ]; then
  warn "Skipping dry-build — /etc/nixos/vexos-variant not found."
  warn "This file is written by the VexOS installer. On a fresh machine, skip is expected."
elif [ ! -f /etc/nixos/hardware-configuration.nix ]; then
  warn "Skipping dry-build — /etc/nixos/hardware-configuration.nix not found."
  warn "Run 'sudo nixos-generate-config' on the target host and retry."
else
  CURRENT_VARIANT=$(cat /etc/nixos/vexos-variant 2>/dev/null || true)
  if [ -z "$CURRENT_VARIANT" ]; then
    warn "Skipping dry-build — /etc/nixos/vexos-variant is empty."
  else
    echo "  Dry-building current machine variant: ${CURRENT_VARIANT}"
    DRYBUILD_RAN=1
    if command -v nixos-rebuild &>/dev/null && sudo -n true 2>/dev/null; then
      if sudo nixos-rebuild dry-build --impure --flake ".#${CURRENT_VARIANT}" 2>&1; then
        pass "nixos-rebuild dry-build .#${CURRENT_VARIANT} passed"
      else
        fail "nixos-rebuild dry-build .#${CURRENT_VARIANT} failed"
        EXIT_CODE=1
      fi
    else
      TOPLEVEL=".#nixosConfigurations.${CURRENT_VARIANT}.config.system.build.toplevel"
      if nix build --dry-run --impure "${TOPLEVEL}" 2>&1; then
        pass "nix build --dry-run .#${CURRENT_VARIANT} passed"
      else
        fail "nix build --dry-run .#${CURRENT_VARIANT} failed"
        EXIT_CODE=1
      fi
    fi
  fi
fi
echo ""

# ---------- CHECK 3: hardware-configuration.nix not tracked (HARD) -----------
echo "[3/12] Checking hardware-configuration.nix is not tracked in git..."
if git ls-files hardware-configuration.nix | grep -q .; then
  fail "hardware-configuration.nix is tracked in git — remove it immediately"
  EXIT_CODE=1
else
  pass "hardware-configuration.nix is not tracked"
fi
echo ""

# ---------- CHECK 4: system.stateVersion present (HARD) ----------------------
echo "[4/12] Verifying system.stateVersion in all configuration files..."
STATEVER_FAIL=0
for CFG in \
  configuration-desktop.nix \
  configuration-htpc.nix \
  configuration-server.nix \
  configuration-headless-server.nix \
  configuration-stateless.nix \
  configuration-vanilla.nix; do
  if [ ! -f "$CFG" ]; then
    fail "$CFG does not exist"
    STATEVER_FAIL=1
  elif grep -q 'system\.stateVersion' "$CFG"; then
    pass "system.stateVersion is present in $CFG"
  else
    fail "system.stateVersion is missing from $CFG"
    STATEVER_FAIL=1
  fi
done
if [ "$STATEVER_FAIL" -ne 0 ]; then
  EXIT_CODE=1
fi
echo ""

# ---------- Early exit if any hard check failed ------------------------------
if [ "$EXIT_CODE" -ne 0 ]; then
  echo "========================================================"
  echo -e "${RED}Preflight FAILED — resolve hard failures before pushing.${RESET}"
  echo "========================================================"
  echo ""
  exit "$EXIT_CODE"
fi

# ---------- CHECK 5: flake.lock validation (WARN / HARD for pinning) ---------
echo "[5/12] Validating flake.lock..."
echo "  --- 5a: flake.lock committed ---"
if ! test -f flake.lock; then
  warn "flake.lock does not exist — run: nix flake lock"
elif git ls-files flake.lock | grep -q .; then
  pass "flake.lock is tracked in git"
else
  warn "flake.lock exists but is not tracked by git — run: git add flake.lock"
fi

echo "  --- 5b: flake.lock pinned inputs ---"
if [ "$HAS_JQ" -eq 1 ] && [ -f flake.lock ]; then
  # Every non-root node that has a "locked" field must also have "locked.rev".
  UNPINNED=$(jq -r '
    .nodes | to_entries[]
    | select(.key != "root")
    | select(.value.locked != null)
    | select(.value.locked.rev == null)
    | .key
  ' flake.lock 2>/dev/null || true)
  if [ -n "$UNPINNED" ]; then
    fail "Unpinned inputs found in flake.lock (missing locked.rev):"
    echo "$UNPINNED" | while read -r name; do
      echo "    - $name"
    done
    EXIT_CODE=1
  else
    pass "All flake.lock inputs have pinned revisions"
  fi
elif [ "$HAS_JQ" -eq 0 ]; then
  warn "Skipping flake.lock pinning check — jq not available"
else
  warn "Skipping flake.lock pinning check — flake.lock not found"
fi

echo "  --- 5c: flake.lock freshness ---"
# Configurable thresholds (days).
FRESHNESS_WARN_DAYS=${PREFLIGHT_FRESHNESS_WARN:-30}
FRESHNESS_ERROR_DAYS=${PREFLIGHT_FRESHNESS_ERROR:-90}

if [ "$HAS_JQ" -eq 1 ] && [ -f flake.lock ]; then
  NOW_EPOCH=$(date +%s)
  STALE_WARN=""
  STALE_ERR=""

  # Check lastModified of each direct input (root's inputs).
  DIRECT_INPUTS=$(jq -r '.nodes.root.inputs | .[] | if type == "array" then .[] else . end' flake.lock 2>/dev/null | sort -u || true)

  for INPUT_NAME in $DIRECT_INPUTS; do
    LAST_MOD=$(jq -r --arg n "$INPUT_NAME" '.nodes[$n].locked.lastModified // empty' flake.lock 2>/dev/null || true)
    [ -n "$LAST_MOD" ] || continue
    AGE_DAYS=$(( (NOW_EPOCH - LAST_MOD) / 86400 ))
    if [ "$AGE_DAYS" -gt "$FRESHNESS_ERROR_DAYS" ]; then
      STALE_ERR="${STALE_ERR}    - ${INPUT_NAME}: ${AGE_DAYS} days old\n"
    elif [ "$AGE_DAYS" -gt "$FRESHNESS_WARN_DAYS" ]; then
      STALE_WARN="${STALE_WARN}    - ${INPUT_NAME}: ${AGE_DAYS} days old\n"
    fi
  done

  if [ -n "$STALE_ERR" ]; then
    warn "Inputs older than ${FRESHNESS_ERROR_DAYS} days (consider 'nix flake update'):"
    echo -e "$STALE_ERR"
  fi
  if [ -n "$STALE_WARN" ]; then
    warn "Inputs older than ${FRESHNESS_WARN_DAYS} days:"
    echo -e "$STALE_WARN"
  fi
  if [ -z "$STALE_ERR" ] && [ -z "$STALE_WARN" ]; then
    pass "All direct inputs updated within ${FRESHNESS_WARN_DAYS} days"
  fi
elif [ "$HAS_JQ" -eq 0 ]; then
  warn "Skipping flake.lock freshness check — jq not available"
else
  warn "Skipping flake.lock freshness check — flake.lock not found"
fi

echo "  --- 5d: direct inputs follow nixpkgs (HARD) ---"
# AGENTS.md: new flake inputs set inputs.nixpkgs.follows = "nixpkgs" unless a
# comment in flake.nix justifies the exception. In flake.lock a follows is an
# array; a plain string means the input pins its own nixpkgs. Add a justified
# exception to NIXPKGS_OWN_PIN_OK below, next to its comment in flake.nix.
# Limit: only a dependency named exactly "nixpkgs" is inspected, so an input
# pinning another name (proxmox-nixos pins nixpkgs-stable) is not covered.
# (impermanence is listed although flake.nix claims it has no nixpkgs
# dependency; flake.lock shows it does. Fix that input, then drop it here.)
NIXPKGS_OWN_PIN_OK="impermanence noctalia vexboard"
if [ "$HAS_JQ" -eq 1 ] && [ -f flake.lock ]; then
  # Direct inputs with a nixpkgs dependency that is not exactly ["nixpkgs"]
  # (a string = own pin; another array = follows some other input).
  if ! OWN_PIN=$(jq -r '
    . as $l | .nodes.root.inputs | to_entries[]
    | select(.value | type == "string")
    | select(($l.nodes[.value].inputs.nixpkgs // ["nixpkgs"]) != ["nixpkgs"])
    | .key
  ' flake.lock 2>&1); then
    fail "5d: jq could not read flake.lock: $OWN_PIN"
    EXIT_CODE=1
    OWN_PIN=""
    JQ_FAILED=1
  fi
  BAD_PIN=""
  for INPUT_NAME in $OWN_PIN; do
    case " $NIXPKGS_OWN_PIN_OK " in
      *" $INPUT_NAME "*) ;;
      *) BAD_PIN="${BAD_PIN}    - ${INPUT_NAME}\n" ;;
    esac
  done
  if [ -n "$BAD_PIN" ]; then
    fail "Inputs pin their own nixpkgs (add inputs.nixpkgs.follows = \"nixpkgs\", or justify in flake.nix and add to NIXPKGS_OWN_PIN_OK):"
    echo -e "$BAD_PIN"
    EXIT_CODE=1
  elif [ "${JQ_FAILED:-0}" -eq 0 ]; then
    pass "Every direct input follows nixpkgs (or is a justified exception)"
  fi
elif [ "$HAS_JQ" -eq 0 ]; then
  warn "Skipping nixpkgs-follows check — jq not available"
else
  warn "Skipping nixpkgs-follows check — flake.lock not found"
fi
echo ""

# ---------- CHECK 6: Nix formatting (WARN) -----------------------------------
echo "[6/12] Checking Nix formatting..."
if command -v nixpkgs-fmt &>/dev/null; then
  if nixpkgs-fmt --check . 2>&1; then
    pass "Nix formatting OK"
  else
    warn "Nix formatting issues found — run nixpkgs-fmt . to fix"
  fi
else
  warn "nixpkgs-fmt not installed — skipping format check"
fi
echo ""

# ---------- CHECK 7: Secret hygiene + backend consistency --------------------
echo "[7/12] Secret hygiene and backend consistency checks..."
TRACKED_NIX=$(git ls-files '*.nix' 2>/dev/null || true)
if [ -z "$TRACKED_NIX" ]; then
  warn "No tracked .nix files found — skipping secret scan"
else
  echo "  --- 7a: Generic hardcoded secret pattern scan (WARN) ---"
  SECRET_MATCHES=$(echo "$TRACKED_NIX" | xargs grep -rEn \
    'password[[:space:]]*=[[:space:]]*"[^"]+"|privateKey[[:space:]]*=[[:space:]]*"[^"]+"|AKIA[0-9A-Z]{16}|[aA][pP][iI][-_]?[kK][eE][yY][[:space:]]*=[[:space:]]*"[^"]+"|secret[[:space:]]*=[[:space:]]*"[^"]+"|token[[:space:]]*=[[:space:]]*"[^"]+"' \
    2>/dev/null || true)
  if [ -n "$SECRET_MATCHES" ]; then
    warn "Possible hardcoded secrets found — review the following matches:"
    echo "$SECRET_MATCHES"
  else
    pass "No hardcoded secret patterns found"
  fi

  echo ""
  echo "  --- 7b: Plaintext service path regression guards (HARD) ---"
  PLAINTEXT_REGRESSION=0

  if grep -Eq 'config\.adminpassFile[[:space:]]*=[[:space:]]*"/etc/nixos/secrets/nextcloud-admin-pass"' modules/server/nextcloud.nix 2>/dev/null; then
    fail "Hardcoded plaintext Nextcloud adminpassFile assignment detected in modules/server/nextcloud.nix"
    PLAINTEXT_REGRESSION=1
  fi

  if grep -Eq 'passwordFile[[:space:]]*=[[:space:]]*"/etc/nixos/secrets/photoprism-password"' modules/server/photoprism.nix 2>/dev/null; then
    fail "Hardcoded plaintext PhotoPrism passwordFile assignment detected in modules/server/photoprism.nix"
    PLAINTEXT_REGRESSION=1
  fi

  if grep -Eq 'environmentFile[[:space:]]*=[[:space:]]*"/etc/nixos/secrets/attic-credentials"' modules/server/attic.nix 2>/dev/null; then
    fail "Hardcoded plaintext attic environmentFile assignment detected in modules/server/attic.nix"
    PLAINTEXT_REGRESSION=1
  fi

  if [ "$PLAINTEXT_REGRESSION" -eq 0 ]; then
    pass "No hardcoded plaintext secret path assignments in server modules"
  else
    EXIT_CODE=1
  fi

  echo ""
  echo "  --- 7c: sops backend declaration consistency (HARD when enabled) ---"
  SOPS_BACKEND_MATCHES=$(echo "$TRACKED_NIX" | xargs grep -En '^[[:space:]]*vexos\.secrets\.backend[[:space:]]*=[[:space:]]*"sops"' 2>/dev/null || true)
  if [ -z "$SOPS_BACKEND_MATCHES" ]; then
    pass "No tracked vexos.secrets.backend = \"sops\" setting detected"
  else
    pass "Detected tracked sops backend enablement"
    echo "$SOPS_BACKEND_MATCHES" | sed 's/^/    /'

    SOPS_DECL_FAIL=0

    SOPS_FILE_MATCHES=$(echo "$TRACKED_NIX" | xargs grep -En '^[[:space:]]*vexos\.secrets\.sopsFile[[:space:]]*=' 2>/dev/null || true)
    if [ -z "$SOPS_FILE_MATCHES" ]; then
      fail "vexos.secrets.backend = \"sops\" requires vexos.secrets.sopsFile to be configured"
      SOPS_DECL_FAIL=1
    fi

    if ! grep -Eq 'sops-nix' flake.nix 2>/dev/null || ! grep -Eq 'nixosModules\.sops' flake.nix 2>/dev/null; then
      fail "flake.nix must include sops-nix input and nixosModules.sops wiring when sops backend is enabled"
      SOPS_DECL_FAIL=1
    fi

    if [ ! -f modules/secrets-sops.nix ]; then
      fail "modules/secrets-sops.nix is required when sops backend is enabled"
      SOPS_DECL_FAIL=1
    else
      for REQUIRED_TOKEN in \
        'nextcloud-admin-pass' \
        'photoprism-password' \
        'attic-server-token-rs256-secret-base64'; do
        if ! grep -Fq "$REQUIRED_TOKEN" modules/secrets-sops.nix 2>/dev/null; then
          fail "modules/secrets-sops.nix missing required declaration token: $REQUIRED_TOKEN"
          SOPS_DECL_FAIL=1
        fi
      done
    fi

    if [ "$SOPS_DECL_FAIL" -eq 0 ]; then
      pass "sops backend declarations are present"
    else
      EXIT_CODE=1
    fi
  fi

  echo ""
  echo "  --- 7d: Nextcloud insecure HTTP exposure declarations (WARN) ---"
  NEXTCLOUD_INSECURE_HTTP_MATCHES=$(echo "$TRACKED_NIX" | xargs grep -En '^[[:space:]]*vexos\.server\.nextcloud\.allowInsecureHttp[[:space:]]*=[[:space:]]*true[[:space:]]*;' 2>/dev/null || true)
  if [ -n "$NEXTCLOUD_INSECURE_HTTP_MATCHES" ]; then
    warn "Tracked explicit insecure Nextcloud HTTP exposure detected (allowInsecureHttp = true):"
    echo "$NEXTCLOUD_INSECURE_HTTP_MATCHES" | sed 's/^/    /'
  else
    pass "No tracked explicit insecure Nextcloud HTTP exposure declarations"
  fi

  echo ""
  echo "  --- 7f: world-writable modes in server modules (HARD) ---"
  # Flags mode = "...", tmpfiles rules and chmod calls whose "other" bits include write.
  # tmpfiles: type token with modifiers (d, d!, v, ...), path, then the mode.
  # chmod: the mode operand directly after any options, optionally quoted.
  # Comment-only lines are dropped.
  WORLD_WRITABLE=$(grep -rEn \
    'mode[[:space:]]*=[[:space:]]*"[0-7]*[2367]"|"[a-zA-Z][-!+~^=]*[[:space:]]+[^[:space:]"]+[[:space:]]+[~:-]*[0-7]*[2367][[:space:]]|chmod[[:space:]]+(-[A-Za-z-]+[[:space:]]+)*["'"'"']?([0-7]*[2367]|([ugoa]*[-+=][rwxXst]*,)*[ugoa]*[ao][ugoa]*[+=][rwxXst]*w[rwxXst]*(,[ugoa]*[-+=][rwxXst]*)*)["'"'"']?([[:space:]]|$)|install[[:space:]][^#]*(-[A-Za-z]*m|--mode=?)[[:space:]]*["'"'"']?[0-7]*[2367]["'"'"']?([[:space:]]|$)' \
    modules/server 2>/dev/null | grep -Ev ':[0-9]+:[[:space:]]*#' || true)
  if [ -n "$WORLD_WRITABLE" ]; then
    fail "World-writable permissions in modules/server:"
    echo "$WORLD_WRITABLE" | sed 's/^/    /'
    EXIT_CODE=1
  else
    pass "No world-writable permissions in server modules"
  fi

  echo ""
  echo "  --- 7e: gitleaks deep secret scan (HARD) ---"
  # Always runs: uses an installed gitleaks if present, otherwise fetches it
  # via nix shell (cached in the store after the first run). Scans full history.
  if command -v gitleaks &>/dev/null; then
    GITLEAKS=(gitleaks)
  else
    GITLEAKS=(nix shell nixpkgs#gitleaks -c gitleaks)
  fi
  if "${GITLEAKS[@]}" detect --source . --no-banner --redact --verbose --exit-code 1; then
    pass "gitleaks: no secrets detected"
  else
    fail "gitleaks: secrets detected (or gitleaks could not run) — review output above"
    EXIT_CODE=1
  fi
fi
echo ""

# ---------- CHECK 8: vexos-update package builds --------------------------
echo "[8/12] Building pkgs.vexos.vexos-update (shellcheck runs at build time)..."
# writeShellApplication (pkgs/vexos-update/default.nix) shellchecks the script
# as part of the build — this is a fast, standalone way to catch shellcheck
# regressions even when CHECK 2's full dry-build is skipped (no sudo, no
# /etc/nixos files present — the common case on a dev machine).
# Built from the overlay against the flake's nixpkgs rather than through a
# nixosConfiguration, which would need /etc/nixos/hardware-configuration.nix.
if nix build --impure --no-link --expr '
    let
      flake = builtins.getFlake (toString ./.);
      pkgs  = import flake.inputs.nixpkgs {
        system   = "x86_64-linux";
        overlays = [ (import ./pkgs) ];
      };
    in pkgs.vexos.vexos-update' 2>&1; then
  pass "pkgs.vexos.vexos-update builds (shellcheck passed)"
else
  fail "pkgs.vexos.vexos-update failed to build — check shellcheck output above"
  EXIT_CODE=1
fi
echo ""

# ---------- CHECK 9: shellcheck on installer scripts (HARD, WARN if no tool) -
echo "[9/12] Running shellcheck on scripts/*.sh and scripts/lib/*.sh..."
# These scripts run as root and partition disks, but are not built by Nix, so
# nothing else lints them. Uses a local shellcheck if present, otherwise fetches
# one via `nix shell`. Findings fail the run; a missing tool only warns.
SHELLCHECK_CMD=()
if command -v shellcheck &>/dev/null; then
  SHELLCHECK_CMD=(shellcheck)
elif nix shell nixpkgs#shellcheck -c true &>/dev/null; then
  SHELLCHECK_CMD=(nix shell nixpkgs#shellcheck -c shellcheck)
fi
if [ "${#SHELLCHECK_CMD[@]}" -eq 0 ]; then
  warn "shellcheck not available (and 'nix shell nixpkgs#shellcheck' failed) — skipping"
elif "${SHELLCHECK_CMD[@]}" -S warning scripts/*.sh scripts/lib/*.sh 2>&1; then
  pass "shellcheck -S warning clean (scripts/*.sh, scripts/lib/*.sh)"
else
  fail "shellcheck reported findings in scripts/ — see output above"
  EXIT_CODE=1
fi
echo ""

# ---------- CHECK 10: server service name derivation (HARD) ------------------
echo "[10/12] Verifying the server service name list still derives..."
# lib/server-service-names.nix reads the service names out of the option
# declarations so that removing a service needs no bookkeeping anywhere. If a
# refactor breaks that derivation it must fail here, in CI — an empty list on a
# host would mark every entry in server-services.nix as dead. The tool itself
# refuses to act on an empty list, but this catches the regression first.
# Inspect the list actually baked into the built tool, rather than re-deriving
# it a second way — this is the exact value a host would act on.
# stderr goes to its own file: nix writes "Git tree is dirty" and flake-config
# warnings there, and folding them into the captured stdout would corrupt the
# store path. --print-out-paths can emit more than one line, so take the last.
PRUNE_ERR=$(mktemp)
if PRUNE_OUT=$(nix build --impure --no-link --print-out-paths \
    ".#packages.x86_64-linux.vexos-prune-services" 2>"$PRUNE_ERR"); then
  PRUNE_BIN="$(printf '%s\n' "$PRUNE_OUT" | tail -1)/bin/vexos-prune-services"
  if [ ! -f "$PRUNE_BIN" ]; then
    fail "built vexos-prune-services but $PRUNE_BIN is missing"
    EXIT_CODE=1
  else
    COUNT=$(sed -n 's/^VALID="\(.*\)"$/\1/p' "$PRUNE_BIN" | head -1 | wc -w)
    if [ "$COUNT" -gt 0 ]; then
      pass "server service names derive ($COUNT services)"
    else
      fail "derived service list is EMPTY — prune tooling would treat every entry as dead"
      EXIT_CODE=1
    fi
  fi
else
  fail "vexos-prune-services failed to build:"
  cat "$PRUNE_ERR"
  EXIT_CODE=1
fi
rm -f "$PRUNE_ERR"
echo ""

# ---------- CHECK 11: justfile (HARD) ---------------------------------------
echo "[11/12] Validating the justfile..."
# The justfile and just/*.just are bash that runs as root on every host, but no
# build step touches them, so lint them here. A missing tool only warns.
if ! command -v just &>/dev/null; then
  warn "just not available — skipping justfile checks"
elif ! JUST_DUMP=$(just --justfile justfile --dump --dump-format json 2>&1); then
  fail "justfile does not parse:"
  echo "$JUST_DUMP"
  EXIT_CODE=1
else
  pass "justfile parses ($(jq '.recipes | length' <<<"$JUST_DUMP") recipes)"

  # 11a: shellcheck every shebang recipe. Each body becomes a script with
  # just's {{...}} interpolations replaced by an exported placeholder variable.
  if [ "${#SHELLCHECK_CMD[@]}" -eq 0 ]; then
    warn "shellcheck not available — skipping recipe lint"
  else
    RECIPE_DIR=$(mktemp -d)
    jq -r '.recipes | to_entries[] | select(.value.shebang) | .key' <<<"$JUST_DUMP" |
      while read -r r; do
        jq -r --arg r "$r" '.recipes[$r].body
            | map(map(if type == "string" then . else "${JUST_INTERP}" end) | join(""))
            | join("\n")' <<<"$JUST_DUMP" |
          sed '1a export JUST_INTERP="x y"' > "$RECIPE_DIR/$r.sh"
      done
    if (cd "$RECIPE_DIR" && "${SHELLCHECK_CMD[@]}" -S warning ./*.sh) &&
       "${SHELLCHECK_CMD[@]}" -S warning just/lib.sh; then
      pass "shellcheck -S warning clean ($(find "$RECIPE_DIR" -name '*.sh' | wc -l) recipes + just/lib.sh)"
    else
      fail "shellcheck reported findings in justfile recipes — see output above"
      EXIT_CODE=1
    fi
    rm -rf "$RECIPE_DIR"
  fi

  # 11b: the hand-kept server service tables must name the same services.
  just_var() { jq -r --arg n "$1" '.assignments[$n].value' <<<"$JUST_DUMP"; }
  NAMES=$(just_var _server_service_names | tr ' ' '\n' | sed '/^$/d' | sort)
  CATALOG=$(just_var _service_catalog | awk -F'|' 'NF >= 2 { print $2 }' | sort)
  RUNTIME=$(just_var _service_runtime | awk -F'|' 'NF >= 2 { sub(/^[ \t]+/, "", $1); print $1 }' | sort)
  if [ "$NAMES" = "$CATALOG" ] && [ "$NAMES" = "$RUNTIME" ]; then
    pass "_server_service_names, _service_catalog and _service_runtime agree ($(wc -l <<<"$NAMES") services)"
  else
    fail "server service tables disagree (< _server_service_names, > other table):"
    echo "  _service_catalog:"; diff <(echo "$NAMES") <(echo "$CATALOG") | grep '^[<>]' | sed 's/^/    /'
    echo "  _service_runtime:"; diff <(echo "$NAMES") <(echo "$RUNTIME") | grep '^[<>]' | sed 's/^/    /'
    EXIT_CODE=1
  fi

  # 11c: …and must cover every service module. Option roots under
  # vexos.server that `just service` deliberately does not manage are listed
  # here; anything else missing from the justfile is drift.
  # The *arr stack is one module (option root `arr`) that the justfile manages
  # as individual components, so the root is excluded and the components are
  # dropped from the justfile side of the comparison.
  JUST_NOT_SERVICES="alertmanager arr bookshelf fluent-bit nasSync proxy storage"
  ARR_COMPONENTS="sabnzbd sonarr radarr lidarr prowlarr qbittorrent bazarr maintainerr"
  MODULE_NAMES=$(grep -vxF -f <(tr ' ' '\n' <<<"$ARR_COMPONENTS") <<<"$NAMES")
  if [ -z "${PRUNE_BIN:-}" ] || [ ! -f "${PRUNE_BIN:-}" ]; then
    warn "derived service list unavailable (check 10 failed) — skipping module coverage check"
  else
    DERIVED=$(sed -n 's/^VALID="\(.*\)"$/\1/p' "$PRUNE_BIN" | head -1 | tr ' ' '\n' |
      sed 's/^kernelBuilder$/kernel-builder/' |
      grep -vxF -f <(tr ' ' '\n' <<<"$JUST_NOT_SERVICES") | sed '/^$/d' | sort)
    if [ "$DERIVED" = "$MODULE_NAMES" ]; then
      pass "justfile manages every server module (excluding: $JUST_NOT_SERVICES)"
    else
      fail "justfile service list does not match modules/server (< modules, > justfile):"
      diff <(echo "$DERIVED") <(echo "$MODULE_NAMES") | grep '^[<>]' | sed 's/^/    /'
      echo "    Add the service to the justfile tables, or to JUST_NOT_SERVICES here."
      EXIT_CODE=1
    fi
  fi
fi
echo ""

# ---------- CHECK 12: host-local files are git-tracked on update (HARD) ------
echo "[12/12] Checking vexos-update force-adds every host-local /etc/nixos file..."
# vexos-update builds from git+file:///etc/nixos, which only sees tracked files.
# A host-local file written after the initial `git init` that is missing from the
# `for _f in ...` force-add loop silently drops out of every `just update` — NAS
# mounts, storage pools and the media group disappear. Plain greps, no Nix
# parsing: the loop is a single line, the wrapper names its side-files as
# ./<file>.nix, and each script that writes a generated config assigns its
# /etc/nixos path to a *_NIX variable (REMOTE_NIX, STORAGE_POOL_NIX, ...).
UPDATE_PKG="pkgs/vexos-update/default.nix"
WRAPPER_TEMPLATE="template/etc-nixos-flake.nix"
# Always checked, even if the greps below stop finding them.
KNOWN_SIDE_FILES="storage-remote.nix storage-pool.nix zfs-pools.nix"

if [ ! -f "$UPDATE_PKG" ] || [ ! -f "$WRAPPER_TEMPLATE" ]; then
  fail "${UPDATE_PKG} or ${WRAPPER_TEMPLATE} not found"
  EXIT_CODE=1
else
  TRACKED_FILES=$(grep -E '^[[:space:]]*for _f in ' "$UPDATE_PKG" \
    | sed -E 's/^.*for _f in //; s/;[[:space:]]*do.*$//' \
    | tr ' ' '\n' | sed '/^$/d' | LC_ALL=C sort -u)
  WRITTEN_FILES=$( {
      tr ' ' '\n' <<<"$KNOWN_SIDE_FILES"
      grep -ohE '\./[A-Za-z0-9_-]+\.nix' "$WRAPPER_TEMPLATE" | sed 's|^\./||'
      grep -hE '^[A-Z_]+_NIX=' scripts/*.sh \
        | grep -oE '/etc/nixos/[A-Za-z0-9_-]+\.nix' | sed 's|.*/||'
    } | sed '/^$/d' | LC_ALL=C sort -u)

  if [ -z "$TRACKED_FILES" ]; then
    fail "no 'for _f in ...' force-add loop found in ${UPDATE_PKG} — update this check"
    EXIT_CODE=1
  else
    UNTRACKED=$(LC_ALL=C comm -23 <(echo "$WRITTEN_FILES") <(echo "$TRACKED_FILES"))
    if [ -n "$UNTRACKED" ]; then
      fail "written into /etc/nixos but not force-added by vexos-update:"
      echo "$UNTRACKED" | sed 's/^/         /'
      echo "         \`just update\` would silently drop these. Add them to the"
      echo "         'for _f in ...' loop in ${UPDATE_PKG}."
      EXIT_CODE=1
    else
      pass "vexos-update force-adds all $(echo "$WRITTEN_FILES" | wc -l | tr -d ' ') host-local files"
    fi
  fi
fi
echo ""

# ---------- Summary ----------------------------------------------------------
echo "========================================================"
if [ "$EXIT_CODE" -eq 0 ]; then
  echo -e "${GREEN}Preflight PASSED — safe to push.${RESET}"
  if [ "$DRYBUILD_RAN" -eq 0 ]; then
    echo -e "${YELLOW}Dry-build was SKIPPED: no config was evaluated here. Only CI evaluates the configs.${RESET}"
  fi
else
  echo -e "${RED}Preflight FAILED — resolve issues before pushing.${RESET}"
fi
echo "========================================================"
echo ""

exit "$EXIT_CODE"
