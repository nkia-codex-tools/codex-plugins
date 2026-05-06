#!/usr/bin/env bash
set -euo pipefail

ACCOUNT_REPO_URL="https://cims2.nkia.net:8443/gitlab/lucida-account.git"
DOCKER_REPO_URL="https://cims2.nkia.net:8443/gitlab/lucida-for-docker.git"

ACCOUNT_REPO_DIR="lucida-account"
DOCKER_REPO_DIR="lucida-for-docker"

TARGET=""
ACCOUNT_BRANCH=""
DOCKER_BRANCH=""
FUNCTIONS_FILE=""
MENUS_FILE=""
WORKDIR="$(pwd)"
CLEANUP_ON_SUCCESS="false"
CLEANUP_PATHS=()

usage() {
  cat <<'USAGE'
Usage:
  sync-lucida-polestar-tsv.sh --target functions|menus|both \
    --account-branch <branch> \
    --docker-branch <branch> \
    [--functions-file <path>] \
    [--menus-file <path>] \
    [--workdir <path>] \
    [--cleanup-on-success]

Examples:
  ./sync-lucida-polestar-tsv.sh \
    --target functions \
    --account-branch feature/account-polestar-function \
    --docker-branch feature/docker-polestar-function \
    --functions-file "C:\Users\jykim\Downloads\POLESTAR 10 기능 리스트_v10.x - 기능 목록.tsv" \
    --workdir "/c/tmp/polestar-function-menu-sync-work-20260504-153000" \
    --cleanup-on-success

  ./sync-lucida-polestar-tsv.sh \
    --target menus \
    --account-branch feature/account-polestar-menu \
    --docker-branch feature/docker-polestar-menu \
    --menus-file "C:\Users\jykim\Downloads\POLESTAR 10 기능 리스트_v10.x - 메뉴 목록.tsv" \
    --workdir "/c/tmp/polestar-function-menu-sync-work-20260504-153000" \
    --cleanup-on-success

  ./sync-lucida-polestar-tsv.sh \
    --target both \
    --account-branch feature/account-polestar-menu \
    --docker-branch feature/docker-polestar-menu \
    --functions-file "C:\Users\jykim\Downloads\POLESTAR 10 기능 리스트_v10.x - 기능 목록.tsv" \
    --menus-file "C:\Users\jykim\Downloads\POLESTAR 10 기능 리스트_v10.x - 메뉴 목록.tsv" \
    --workdir "/c/tmp/polestar-function-menu-sync-work-20260504-153000" \
    --cleanup-on-success
USAGE
}

die() {
  echo "ERROR: $*" >&2
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --target)
      [[ $# -ge 2 ]] || die "--target requires a value"
      TARGET="$2"
      shift 2
      ;;
    --account-branch)
      [[ $# -ge 2 ]] || die "--account-branch requires a value"
      ACCOUNT_BRANCH="$2"
      shift 2
      ;;
    --docker-branch)
      [[ $# -ge 2 ]] || die "--docker-branch requires a value"
      DOCKER_BRANCH="$2"
      shift 2
      ;;
    --functions-file)
      [[ $# -ge 2 ]] || die "--functions-file requires a value"
      FUNCTIONS_FILE="$2"
      shift 2
      ;;
    --menus-file)
      [[ $# -ge 2 ]] || die "--menus-file requires a value"
      MENUS_FILE="$2"
      shift 2
      ;;
    --workdir)
      [[ $# -ge 2 ]] || die "--workdir requires a value"
      WORKDIR="$2"
      shift 2
      ;;
    --cleanup-on-success)
      CLEANUP_ON_SUCCESS="true"
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die "Unknown argument: $1"
      ;;
  esac
done

case "$TARGET" in
  functions|menus|both) ;;
  "") usage; die "--target is required" ;;
  *) die "--target must be one of: functions, menus, both" ;;
esac

[[ -n "$ACCOUNT_BRANCH" ]] || die "--account-branch is required"
[[ -n "$DOCKER_BRANCH" ]] || die "--docker-branch is required"
[[ -n "$WORKDIR" ]] || die "--workdir must not be empty"

if [[ "$TARGET" == "functions" || "$TARGET" == "both" ]]; then
  [[ -n "$FUNCTIONS_FILE" ]] || die "--functions-file is required for target '$TARGET'"
  [[ -f "$FUNCTIONS_FILE" ]] || die "Functions TSV not found: $FUNCTIONS_FILE"
  [[ -s "$FUNCTIONS_FILE" ]] || die "Functions TSV is empty: $FUNCTIONS_FILE"
fi

if [[ "$TARGET" == "menus" || "$TARGET" == "both" ]]; then
  [[ -n "$MENUS_FILE" ]] || die "--menus-file is required for target '$TARGET'"
  [[ -f "$MENUS_FILE" ]] || die "Menus TSV not found: $MENUS_FILE"
  [[ -s "$MENUS_FILE" ]] || die "Menus TSV is empty: $MENUS_FILE"
fi

commit_message() {
  case "$TARGET" in
    functions) echo "chore(account): update Polestar functions TSV" ;;
    menus) echo "chore(account): update Polestar menus TSV" ;;
    both) echo "chore(account): update Polestar functions and menus TSV" ;;
  esac
}

ensure_repo() {
  local repo_url="$1"
  local repo_dir="$2"
  local result_var="$3"

  mkdir -p "$WORKDIR"

  if [[ -d "$WORKDIR/$repo_dir/.git" ]]; then
    printf -v "$result_var" "false"
    return
  fi

  if [[ -e "$WORKDIR/$repo_dir" ]]; then
    die "$WORKDIR/$repo_dir exists but is not a Git repository"
  fi

  echo "Checking Git access: $repo_url"
  git ls-remote "$repo_url" HEAD >/dev/null
  echo "Cloning $repo_url into $WORKDIR/$repo_dir"
  git clone "$repo_url" "$WORKDIR/$repo_dir"
  printf -v "$result_var" "true"
}

ensure_clean_worktree() {
  local repo_path="$1"
  if [[ -n "$(git -C "$repo_path" status --porcelain)" ]]; then
    git -C "$repo_path" status --short
    die "Local changes exist in $repo_path. Commit, stash, or clean them before syncing."
  fi
}

checkout_branch() {
  local repo_path="$1"
  local branch="$2"
  local result_var="$3"
  local local_sha=""
  local remote_sha=""

  git -C "$repo_path" fetch origin

  if git -C "$repo_path" show-ref --verify --quiet "refs/remotes/origin/$branch"; then
    if git -C "$repo_path" show-ref --verify --quiet "refs/heads/$branch"; then
      local_sha="$(git -C "$repo_path" rev-parse "refs/heads/$branch")"
      remote_sha="$(git -C "$repo_path" rev-parse "refs/remotes/origin/$branch")"
      if [[ "$local_sha" != "$remote_sha" ]]; then
        die "Local branch '$branch' differs from origin/$branch in $repo_path. Reconcile it before syncing."
      fi
      git -C "$repo_path" checkout "$branch"
    else
      git -C "$repo_path" checkout -b "$branch" "origin/$branch"
    fi
    printf -v "$result_var" "existing"
    return
  fi

  if ! git -C "$repo_path" show-ref --verify --quiet "refs/remotes/origin/develop"; then
    die "origin/develop does not exist in $repo_path"
  fi

  if git -C "$repo_path" show-ref --verify --quiet "refs/heads/$branch"; then
    die "Local branch '$branch' exists but origin/$branch does not in $repo_path. Reconcile it before syncing."
  fi

  git -C "$repo_path" checkout -b "$branch" "origin/develop"
  printf -v "$result_var" "created"
}

copy_requested_files() {
  local repo_path="$1"
  local dest_dir="$2"

  mkdir -p "$repo_path/$dest_dir"

  if [[ "$TARGET" == "functions" || "$TARGET" == "both" ]]; then
    cp "$FUNCTIONS_FILE" "$repo_path/$dest_dir/functions.tsv"
  fi

  if [[ "$TARGET" == "menus" || "$TARGET" == "both" ]]; then
    cp "$MENUS_FILE" "$repo_path/$dest_dir/menus.tsv"
  fi
}

stage_requested_files() {
  local repo_path="$1"
  local dest_dir="$2"

  if [[ "$TARGET" == "functions" || "$TARGET" == "both" ]]; then
    git -C "$repo_path" add "$dest_dir/functions.tsv"
  fi

  if [[ "$TARGET" == "menus" || "$TARGET" == "both" ]]; then
    git -C "$repo_path" add "$dest_dir/menus.tsv"
  fi
}

print_requested_files() {
  local dest_dir="$1"

  if [[ "$TARGET" == "functions" || "$TARGET" == "both" ]]; then
    echo "  - $dest_dir/functions.tsv"
  fi

  if [[ "$TARGET" == "menus" || "$TARGET" == "both" ]]; then
    echo "  - $dest_dir/menus.tsv"
  fi
}

sync_repo() {
  local name="$1"
  local repo_url="$2"
  local repo_dir="$3"
  local branch="$4"
  local dest_dir="$5"
  local branch_state=""
  local repo_path="$WORKDIR/$repo_dir"
  local commit_hash=""
  local push_status="skipped"
  local changed="no"
  local cloned_now="false"

  echo
  echo "== $name =="
  ensure_repo "$repo_url" "$repo_dir" cloned_now
  ensure_clean_worktree "$repo_path"
  checkout_branch "$repo_path" "$branch" branch_state
  ensure_clean_worktree "$repo_path"

  copy_requested_files "$repo_path" "$dest_dir"

  echo "Requested files:"
  print_requested_files "$dest_dir"
  echo "git status --short:"
  git -C "$repo_path" status --short
  echo "git diff --stat:"
  git -C "$repo_path" diff --stat

  stage_requested_files "$repo_path" "$dest_dir"

  if git -C "$repo_path" diff --cached --quiet; then
    echo "No changes to commit for $name"
  else
    changed="yes"
    git -C "$repo_path" commit -m "$(commit_message)"
    commit_hash="$(git -C "$repo_path" rev-parse HEAD)"
    if [[ "$branch_state" == "created" ]]; then
      git -C "$repo_path" push -u origin "$branch"
    else
      git -C "$repo_path" push origin "$branch"
    fi
    push_status="success"
  fi

  echo
  echo "RESULT repo=$name"
  echo "RESULT target=$TARGET"
  echo "RESULT branch=$branch"
  echo "RESULT branch_state=$branch_state"
  echo "RESULT changed=$changed"
  echo "RESULT commit_hash=${commit_hash:-none}"
  echo "RESULT push_status=$push_status"
  echo "RESULT cloned_now=$cloned_now"
  echo "RESULT files:"
  print_requested_files "$dest_dir"

  if [[ "$cloned_now" == "true" ]]; then
    CLEANUP_PATHS+=("$repo_path")
  fi
}

cleanup_created_repos() {
  local repo_path=""
  local repo_abs=""
  local repo_top=""
  local workdir_abs=""

  if [[ "$CLEANUP_ON_SUCCESS" != "true" ]]; then
    echo
    echo "Cleanup: skipped"
    return
  fi

  if [[ "${#CLEANUP_PATHS[@]}" -eq 0 ]]; then
    echo
    echo "Cleanup: requested, but no repositories were cloned by this run"
    return
  fi

  workdir_abs="$(cd "$WORKDIR" && pwd -P)"

  echo
  echo "Cleanup: removing repositories cloned by this successful run"

  for repo_path in "${CLEANUP_PATHS[@]}"; do
    [[ -n "$repo_path" ]] || die "Cleanup safety check failed: empty repository path"
    [[ -d "$repo_path/.git" ]] || die "Cleanup safety check failed: not a Git repository: $repo_path"

    repo_abs="$(cd "$repo_path" && pwd -P)"
    repo_top="$(git -C "$repo_path" rev-parse --show-toplevel)"
    repo_top="$(cd "$repo_top" && pwd -P)"

    [[ "$repo_abs" == "$repo_top" ]] || die "Cleanup safety check failed: repository path is not the top-level checkout: $repo_path"

    case "$repo_abs" in
      "$workdir_abs/$ACCOUNT_REPO_DIR"|"$workdir_abs/$DOCKER_REPO_DIR") ;;
      *) die "Cleanup safety check failed: unexpected repository path: $repo_abs" ;;
    esac

    ensure_clean_worktree "$repo_path"
    echo "  - $repo_path"
    rm -rf -- "$repo_path"
  done
}

sync_repo \
  "lucida-account" \
  "$ACCOUNT_REPO_URL" \
  "$ACCOUNT_REPO_DIR" \
  "$ACCOUNT_BRANCH" \
  "src/main/resources/functions"

sync_repo \
  "lucida-for-docker" \
  "$DOCKER_REPO_URL" \
  "$DOCKER_REPO_DIR" \
  "$DOCKER_BRANCH" \
  "polestar/domain/account/functions"

cleanup_created_repos

echo
echo "Done."
