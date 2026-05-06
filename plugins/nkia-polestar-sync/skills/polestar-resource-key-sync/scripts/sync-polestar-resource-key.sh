#!/usr/bin/env bash
set -euo pipefail

ACCOUNT_REPO_URL="https://cims2.nkia.net:8443/gitlab/lucida-account.git"
ACCOUNT_REPO_DIR="lucida-account"

RESOURCE_DEST="src/test/resources/message-resource.tsv"
MESSAGES_KO="src/main/resources/META-INF/messages_ko_kr.properties"
MESSAGES_EN="src/main/resources/META-INF/messages_en_us.properties"
MESSAGES_JA="src/main/resources/META-INF/messages_ja_jp.properties"

ACCOUNT_BRANCH=""
RESOURCE_FILE=""
WORKDIR="$(pwd)/polestar-resource-key-sync-work"
CLEANUP_ON_SUCCESS="false"
CLEANUP_PATHS=()

usage() {
  cat <<'USAGE'
Usage:
  sync-polestar-resource-key.sh \
    --account-branch <branch> \
    --resource-file <path> \
    [--workdir <path>] \
    [--cleanup-on-success]

Examples:
  ./sync-polestar-resource-key.sh \
    --account-branch feature/account-polestar-resource \
    --resource-file "C:\Users\jykim\Downloads\POLESTAR 10 리소스 키_v10.x - message-resource.tsv"

  ./sync-polestar-resource-key.sh \
    --account-branch feature/account-polestar-resource \
    --resource-file "C:\Users\jykim\Downloads\POLESTAR 10 리소스 키_v10.x - message-resource.tsv" \
    --workdir "/c/tmp/polestar-resource-key-sync-work-20260504-153000" \
    --cleanup-on-success
USAGE
}

die() {
  echo "ERROR: $*" >&2
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --account-branch)
      [[ $# -ge 2 ]] || die "--account-branch requires a value"
      ACCOUNT_BRANCH="$2"
      shift 2
      ;;
    --resource-file)
      [[ $# -ge 2 ]] || die "--resource-file requires a value"
      RESOURCE_FILE="$2"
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

[[ -n "$ACCOUNT_BRANCH" ]] || die "--account-branch is required"
[[ -n "$RESOURCE_FILE" ]] || die "--resource-file is required"
[[ -n "$WORKDIR" ]] || die "--workdir must not be empty"
[[ -f "$RESOURCE_FILE" ]] || die "Resource TSV not found: $RESOURCE_FILE"
[[ -s "$RESOURCE_FILE" ]] || die "Resource TSV is empty: $RESOURCE_FILE"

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

push_branch() {
  local repo_path="$1"
  local branch="$2"
  local branch_state="$3"

  if [[ "$branch_state" == "created" ]]; then
    git -C "$repo_path" push -u origin "$branch"
  else
    git -C "$repo_path" push origin "$branch"
  fi
}

run_account_cmp() {
  local repo_path="$1"
  local gradle_log="$repo_path/polestar-resource-key-cmp.log"

  echo "Running ./gradlew cmp in $repo_path"
  if (cd "$repo_path" && ./gradlew cmp >"$gradle_log" 2>&1); then
    echo "Gradle cmp succeeded"
    rm -f "$gradle_log"
    return
  fi

  if [[ -f "$repo_path/gradlew.bat" ]]; then
    echo "./gradlew cmp failed; retrying ./gradlew.bat cmp"
    if (cd "$repo_path" && ./gradlew.bat cmp >"$gradle_log" 2>&1); then
      echo "Gradle cmp succeeded with gradlew.bat"
      rm -f "$gradle_log"
      return
    fi
  fi

  echo "Gradle cmp failed. Last output:" >&2
  tail -n 80 "$gradle_log" >&2 || true
  die "./gradlew cmp failed in $repo_path"
}

verify_generated_messages() {
  local repo_path="$1"
  local file=""

  for file in "$MESSAGES_KO" "$MESSAGES_EN" "$MESSAGES_JA"; do
    [[ -f "$repo_path/$file" ]] || die "Generated properties not found: $repo_path/$file"
  done
}

print_status_and_stat() {
  local repo_path="$1"

  echo "git status --short:"
  git -C "$repo_path" status --short
  echo "git diff --stat:"
  git -C "$repo_path" diff --stat
}

sync_account_repo() {
  local branch_state=""
  local cloned_now="false"
  local repo_path="$WORKDIR/$ACCOUNT_REPO_DIR"
  local commit_hash=""
  local push_status="skipped"
  local changed="no"

  echo
  echo "== lucida-account =="
  ensure_repo "$ACCOUNT_REPO_URL" "$ACCOUNT_REPO_DIR" cloned_now
  ensure_clean_worktree "$repo_path"
  checkout_branch "$repo_path" "$ACCOUNT_BRANCH" branch_state
  ensure_clean_worktree "$repo_path"

  mkdir -p "$repo_path/$(dirname "$RESOURCE_DEST")"
  cp "$RESOURCE_FILE" "$repo_path/$RESOURCE_DEST"

  run_account_cmp "$repo_path"
  verify_generated_messages "$repo_path"

  print_status_and_stat "$repo_path"

  git -C "$repo_path" add "$RESOURCE_DEST" "$MESSAGES_KO" "$MESSAGES_EN" "$MESSAGES_JA"

  if git -C "$repo_path" diff --cached --quiet; then
    echo "No changes to commit for lucida-account"
  else
    changed="yes"
    git -C "$repo_path" commit -m "chore(account): update Polestar message resources"
    commit_hash="$(git -C "$repo_path" rev-parse HEAD)"
    push_branch "$repo_path" "$ACCOUNT_BRANCH" "$branch_state"
    push_status="success"
  fi

  echo
  echo "RESULT repo=lucida-account"
  echo "RESULT branch=$ACCOUNT_BRANCH"
  echo "RESULT branch_state=$branch_state"
  echo "RESULT gradle_cmp=success"
  echo "RESULT changed=$changed"
  echo "RESULT commit_hash=${commit_hash:-none}"
  echo "RESULT push_status=$push_status"
  echo "RESULT cloned_now=$cloned_now"
  echo "RESULT files:"
  echo "  - $RESOURCE_DEST"
  echo "  - $MESSAGES_KO"
  echo "  - $MESSAGES_EN"
  echo "  - $MESSAGES_JA"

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
      "$workdir_abs/$ACCOUNT_REPO_DIR") ;;
      *) die "Cleanup safety check failed: unexpected repository path: $repo_abs" ;;
    esac

    ensure_clean_worktree "$repo_path"
    echo "  - $repo_path"
    rm -rf -- "$repo_path"
  done
}

sync_account_repo
cleanup_created_repos

echo
echo "Done."
