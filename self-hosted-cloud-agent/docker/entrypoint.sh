#!/usr/bin/env bash
set -euo pipefail

# remote = My Machines (personal user API key, no Enterprise plan)
# pool   = Self-Hosted Pool (service account API key, Enterprise plan)
WORKER_MODE="${CURSOR_WORKER_MODE:-remote}"
WORKER_DIR="${CURSOR_WORKER_DIR:-/workspace}"
LABELS_FILE="${CURSOR_WORKER_LABELS_FILE:-/etc/cursor/labels.json}"
REPOSITORY_URL="${WORKER_REPOSITORY_URL:-}"
GIT_BRANCH="${WORKER_GIT_BRANCH:-main}"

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
git config --global --add safe.directory "${WORKER_DIR}"

git_clone_url() {
  local url="$1"
  local path="${url#https://github.com/}"
  path="${path#http://github.com/}"
  path="${path#git@github.com:}"
  path="${path%.git}"

  if [[ -n "${GITHUB_TOKEN:-}" ]]; then
    printf 'https://x-access-token:%s@github.com/%s.git\n' "${GITHUB_TOKEN}" "${path}"
  else
    printf '%s\n' "${url}"
  fi
}

setup_github_auth() {
  if [[ -n "${GITHUB_TOKEN:-}" ]]; then
    git config --global credential.helper store
    printf 'https://x-access-token:%s@github.com\n' "${GITHUB_TOKEN}" >"${HOME}/.git-credentials"
    chmod 600 "${HOME}/.git-credentials"
  fi

  if [[ -f "${GITHUB_SSH_KEY_FILE:-}" ]]; then
    install -d -m 0700 "${HOME}/.ssh"
    install -m 0600 "${GITHUB_SSH_KEY_FILE}" "${HOME}/.ssh/id_ed25519"
    ssh-keyscan -t ed25519 github.com >>"${HOME}/.ssh/known_hosts" 2>/dev/null || true
  elif [[ -n "${GITHUB_SSH_KEY:-}" ]]; then
    install -d -m 0700 "${HOME}/.ssh"
    printf '%s\n' "${GITHUB_SSH_KEY}" >"${HOME}/.ssh/id_ed25519"
    chmod 600 "${HOME}/.ssh/id_ed25519"
    ssh-keyscan -t ed25519 github.com >>"${HOME}/.ssh/known_hosts" 2>/dev/null || true
  fi
}

repository_is_valid() {
  local url="$1"
  grep -qE '(github\.com[:/][^/]+/[^/]+|gitlab\.com[:/][^/]+/[^/]+|bitbucket\.org[:/][^/]+/[^/]+)' <<<"${url}"
}

workspace_needs_clone() {
  if [[ ! -d "${WORKER_DIR}/.git" ]]; then
    return 0
  fi
  if ! git -C "${WORKER_DIR}" rev-parse HEAD &>/dev/null; then
    return 0
  fi
  return 1
}

clear_workspace_contents() {
  mkdir -p "${WORKER_DIR}"
  # Bind mounts cannot be removed (Device or resource busy); clear contents only.
  find "${WORKER_DIR}" -mindepth 1 -maxdepth 1 -exec rm -rf {} +
}

clone_repository() {
  local clone_url branch="${GIT_BRANCH}" parent tmp
  clone_url="$(git_clone_url "${REPOSITORY_URL}")"

  echo "Cloning ${REPOSITORY_URL} into ${WORKER_DIR} (branch: ${branch})..." >&2
  clear_workspace_contents

  parent="$(dirname "${WORKER_DIR}")"
  tmp="$(mktemp -d "${parent}/.cursor-clone.XXXXXX")"

  if git clone --branch "${branch}" --depth "${WORKER_GIT_DEPTH:-1}" "${clone_url}" "${tmp}" 2>/dev/null; then
    :
  else
    rm -rf "${tmp}"
    tmp="$(mktemp -d "${parent}/.cursor-clone.XXXXXX")"
    git clone --depth "${WORKER_GIT_DEPTH:-1}" "${clone_url}" "${tmp}"
    git -C "${tmp}" checkout "${branch}" 2>/dev/null \
      || git -C "${tmp}" checkout -b "${branch}" "origin/${branch}" 2>/dev/null \
      || true
  fi

  shopt -s dotglob nullglob
  mv "${tmp}"/* "${WORKER_DIR}/"
  shopt -u dotglob nullglob
  rm -rf "${tmp}"
}

ensure_repository_access() {
  if [[ -n "${GITHUB_TOKEN:-}" || -f "${GITHUB_SSH_KEY_FILE:-}" || -n "${GITHUB_SSH_KEY:-}" ]]; then
    return 0
  fi

  if git ls-remote "${REPOSITORY_URL}" &>/dev/null; then
    return 0
  fi

  cat >&2 <<'EOF'
Cannot access WORKER_REPOSITORY_URL (private repo or unreachable).

For private GitHub repos, set GITHUB_TOKEN to a personal access token with repo scope:
  https://github.com/settings/tokens

Or provide an SSH deploy key:
  GITHUB_SSH_KEY_FILE=/run/secrets/github_ssh_key

Or bind-mount an existing local clone with WORKSPACE_VOLUME=/path/to/clone
EOF
  return 1
}

setup_github_auth

if [[ -z "${REPOSITORY_URL}" ]]; then
  if [[ -d "${WORKER_DIR}/.git" ]] && git -C "${WORKER_DIR}" remote get-url origin &>/dev/null; then
    REPOSITORY_URL="$(git -C "${WORKER_DIR}" remote get-url origin)"
  else
    cat >&2 <<'EOF'
Set WORKER_REPOSITORY_URL=https://github.com/owner/repo.git so the worker can clone
the repository, or mount an existing git checkout at CURSOR_WORKER_DIR.
EOF
    exit 1
  fi
fi

if ! repository_is_valid "${REPOSITORY_URL}"; then
  cat >&2 <<EOF
WORKER_REPOSITORY_URL does not look like a valid owner/repo URL: ${REPOSITORY_URL}

Use a full git remote, for example:
  https://github.com/ced455/Ground-Pilot.git
  git@github.com:ced455/Ground-Pilot.git
EOF
  exit 1
fi

if workspace_needs_clone; then
  ensure_repository_access
  clone_repository
elif [[ -n "${GITHUB_TOKEN:-}" ]]; then
  origin_url="$(git -C "${WORKER_DIR}" remote get-url origin 2>/dev/null || true)"
  if [[ -n "${origin_url}" && "${origin_url}" != *"x-access-token"* ]]; then
    git -C "${WORKER_DIR}" remote set-url origin "$(git_clone_url "${origin_url}")"
  fi
  git -C "${WORKER_DIR}" fetch --depth "${WORKER_GIT_DEPTH:-1}" origin "${GIT_BRANCH}" 2>/dev/null || true
fi

git config --global --add safe.directory "${WORKER_DIR}"

if ! git -C "${WORKER_DIR}" remote get-url origin &>/dev/null; then
  git -C "${WORKER_DIR}" remote add origin "${REPOSITORY_URL}"
fi

if ! git -C "${WORKER_DIR}" rev-parse HEAD &>/dev/null; then
  echo "Workspace at ${WORKER_DIR} has no commits after clone/setup." >&2
  exit 1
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
