#!/usr/bin/env bash
set -euo pipefail

# remote = My Machines (personal user API key, no Enterprise plan)
# pool   = Self-Hosted Pool (service account API key, Enterprise plan)
WORKER_MODE="${CURSOR_WORKER_MODE:-remote}"
WORKER_DIR="${CURSOR_WORKER_DIR:-/workspace}"
LABELS_FILE="${CURSOR_WORKER_LABELS_FILE:-/etc/cursor/labels.json}"

case "${WORKER_MODE}" in
  remote|machine|my-machines)
    WORKER_MODE=remote
    IDLE_TIMEOUT="${CURSOR_WORKER_IDLE_RELEASE_TIMEOUT:-0}"
    ;;
  pool)
    IDLE_TIMEOUT="${CURSOR_WORKER_IDLE_RELEASE_TIMEOUT:-600}"
    ;;
  *)
    echo "CURSOR_WORKER_MODE must be 'remote' or 'pool' (got: ${WORKER_MODE})." >&2
    exit 1
    ;;
esac

if [[ -z "${CURSOR_AUTH_TOKEN_FILE:-}" && -z "${CURSOR_API_KEY:-}" ]]; then
  if [[ "${WORKER_MODE}" == "pool" ]]; then
    cat >&2 <<'EOF'
CURSOR_API_KEY must be set to a Cursor service account API key for pool mode.
Create one in the Cursor dashboard under Settings > API Keys > Service Accounts
(Enterprise plan), then pass it with --api-key or the CURSOR_API_KEY environment variable.
EOF
  else
    cat >&2 <<'EOF'
CURSOR_API_KEY must be set to a personal user API key for remote (My Machines) mode.
Create one at https://cursor.com/dashboard/api, then pass it with --api-key or the
CURSOR_API_KEY environment variable.
Personal user API keys cannot start pool workers. Omit --pool (CURSOR_WORKER_MODE=remote).
EOF
  fi
  exit 1
fi

mkdir -p "${WORKER_DIR}"

if [[ ! -d "${WORKER_DIR}/.git" && -n "${WORKER_REPOSITORY_URL:-}" ]]; then
  git -C "${WORKER_DIR}" init --initial-branch=main >/dev/null
  git -C "${WORKER_DIR}" remote add origin "${WORKER_REPOSITORY_URL}"
fi

if [[ -n "${CURSOR_WORKER_LABELS_JSON:-}" ]]; then
  LABELS_FILE="/tmp/cursor-worker-labels.json"
  printf '%s\n' "${CURSOR_WORKER_LABELS_JSON}" >"${LABELS_FILE}"
fi

args=(
  worker
  --worker-dir "${WORKER_DIR}"
  --idle-release-timeout "${IDLE_TIMEOUT}"
)

if [[ "${WORKER_MODE}" == "pool" ]]; then
  POOL_NAME="${CURSOR_WORKER_POOL_NAME:-lab}"
  args+=(--pool --pool-name "${POOL_NAME}")
elif [[ -n "${CURSOR_WORKER_NAME:-}" ]]; then
  args+=(--name "${CURSOR_WORKER_NAME}")
fi

if [[ -f "${LABELS_FILE}" ]]; then
  args+=(--labels-file "${LABELS_FILE}")
fi

if [[ -n "${CURSOR_WORKER_MANAGEMENT_ADDR:-}" ]]; then
  args+=(--management-addr "${CURSOR_WORKER_MANAGEMENT_ADDR}")
fi

if [[ -n "${CURSOR_AUTH_TOKEN_FILE:-}" ]]; then
  args+=(--auth-token-file "${CURSOR_AUTH_TOKEN_FILE}")
fi

if [[ "${CURSOR_WORKER_VERBOSE:-}" == "true" || "${CURSOR_WORKER_VERBOSE:-}" == "1" ]]; then
  args+=(start --verbose)
else
  args+=(start)
fi

exec agent "${args[@]}"
