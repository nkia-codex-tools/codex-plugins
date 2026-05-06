---
name: polestar-function-menu-sync
description: Use this skill only for syncing Polestar account functions.tsv or menus.tsv into lucida-account and lucida-for-docker using user-provided local TSV file paths and repository-specific branches. Trigger on Polestar 기능 등록, Polestar 메뉴 등록, Polestar 기능 메뉴 등록, or Polestar TSV 반영. Do not use for generic menu/function requests unless Polestar TSV sync is clearly intended.
---

# Polestar Function Menu Sync

## Trigger Gate

Use this skill only when the request clearly says Polestar function/menu TSV sync for account repositories.

Strong triggers include:

- `Polestar 기능 등록해줘`
- `Polestar 메뉴 등록해줘`
- `Polestar 기능 메뉴 등록해줘`
- `Polestar 기능 메뉴 둘 다 등록해줘`
- `Polestar 기능 반영해줘`
- `Polestar 메뉴 반영해줘`
- `Polestar TSV 반영해줘`
- `Polestar account 기능/메뉴 등록해줘`

Do not use this skill for generic requests such as `기능 등록해줘`, `메뉴 등록해줘`, `메뉴 수정해줘`, or `기능 추가해줘`. Ask: `Polestar 기능/메뉴 TSV 반영 작업을 말하는 건가요?`

## Decide Target

Infer the requested target from the user message:

- `functions`: Polestar 기능 등록, 기능 반영
- `menus`: Polestar 메뉴 등록, 메뉴 반영
- `both`: Polestar 기능 메뉴 등록, 기능 메뉴 둘 다 등록, 기능과 메뉴 둘 다 반영

Ask the user to clarify if the target is ambiguous. Do not start file changes until the target is clear.

Only require inputs needed for the target:

- `functions`: require only the function TSV path; do not ask for, copy, stage, or commit `menus.tsv`.
- `menus`: require only the menu TSV path; do not ask for, copy, stage, or commit `functions.tsv`.
- `both`: require both function and menu TSV paths.

## Parse Inputs

Parse natural-language local file paths carefully. Treat a full quoted string as one path, including Korean text, spaces, parentheses, hyphens, and dots. Never split paths on spaces.

Common labels:

- Function TSV: `기능 파일 위치`, `기능 파일은 아래 경로`, `기능 TSV는 여기`, `기능 TSV`
- Menu TSV: `메뉴 파일 위치`, `메뉴 파일은 아래 경로`, `메뉴 TSV는 이 파일`, `메뉴 TSV`

Rules:

- Use the user-provided local TSV path exactly. Do not guess paths.
- If a file cannot be clearly classified as function or menu, ask before changing files.
- Copy the function file as `functions.tsv`.
- Copy the menu file as `menus.tsv`.
- Stop if a required TSV file does not exist or is empty.
- If Codex cannot read the path, tell the user to copy it into the workspace or allow that directory when running Codex.
- Do not modify TSV contents.

Windows path notes:

- Native Windows may use `C:\Users\...`.
- Git Bash may need `/c/Users/...`.
- WSL may need `/mnt/c/Users/...`.
- If the current shell cannot read the provided Windows path, ask the user to convert the path or copy the file into the workspace.

Branch parsing:

- Require separate branch names for `lucida-account` and `lucida-for-docker`.
- Do not use default branch names.
- Use one branch name for both repositories only when the user explicitly says both repositories use the same branch.
- If either branch is unclear, ask before changing files.

## Repositories

Repositories and destination files:

- `https://cims2.nkia.net:8443/gitlab/lucida-account.git`
  - `src/main/resources/functions/functions.tsv`
  - `src/main/resources/functions/menus.tsv`
- `https://cims2.nkia.net:8443/gitlab/lucida-for-docker.git`
  - `polestar/domain/account/functions/functions.tsv`
  - `polestar/domain/account/functions/menus.tsv`

Use local Git credentials only. Never store GitLab credentials, passwords, tokens, cookies, or SSH private keys in this skill or its scripts. If clone, fetch, or push authentication fails, tell the user to configure local Git authentication and stop. Do not ask the user to paste credentials into a prompt.

## Preferred Script

Prefer the bundled script when possible:

```bash
./scripts/sync-lucida-polestar-tsv.sh \
  --target both \
  --account-branch feature/account-polestar-menu \
  --docker-branch feature/docker-polestar-menu \
  --functions-file "C:\Users\jykim\Downloads\POLESTAR 10 기능 리스트_v10.x - 기능 목록.tsv" \
  --menus-file "C:\Users\jykim\Downloads\POLESTAR 10 기능 리스트_v10.x - 메뉴 목록.tsv" \
  --workdir "/c/tmp/polestar-function-menu-sync-work-20260504-153000" \
  --cleanup-on-success
```

From outside the skill directory, run the script by absolute path:

```bash
"/path/to/polestar-function-menu-sync/scripts/sync-lucida-polestar-tsv.sh" ...
```

The script clones or reuses `lucida-account` and `lucida-for-docker` under the current working directory unless `--workdir` is supplied.

For one-time sync work, prefer a fresh temporary workdir such as `/c/tmp/polestar-function-menu-sync-work-20260504-153000` and pass `--cleanup-on-success`. This cleanup removes only repository directories cloned by the current script run after both repositories finish successfully. It does not delete existing local checkouts that were already present before the run.

Do not use cleanup if the user wants to inspect local diffs, continue editing the cloned repositories, or keep a warm checkout for repeated work.

## Manual Workflow

For each repository, process independently:

1. Verify required TSV files exist and are non-empty.
2. Clone the repository if the local checkout does not exist; otherwise use the existing checkout.
3. Stop if the local checkout has uncommitted changes.
4. Run `git fetch origin`.
5. If the requested branch exists on `origin`, check it out from the remote branch.
6. If the requested branch does not exist on `origin`, verify `origin/develop` exists and create a new branch from `origin/develop`.
7. Copy only requested TSV files into the destination directory.
8. Show `git status --short` and `git diff --stat`.
9. Stage only requested destination files. Never run `git add .`.
10. If staged changes exist, commit with the required message and push.
11. If no changes exist, do not commit or push.
12. For temporary one-time clones, remove only clones created during the successful run; never delete pre-existing checkouts or any repository with local changes.

Push rules:

- Existing remote branch: `git push origin <branch>`
- Newly created branch: `git push -u origin <branch>`
- Never force push.

Commit messages:

- `functions`: `chore(account): update Polestar functions TSV`
- `menus`: `chore(account): update Polestar menus TSV`
- `both`: `chore(account): update Polestar functions and menus TSV`

## Final Response

Summarize:

- Target: `functions`, `menus`, or `both`
- Function TSV path used, if applicable
- Menu TSV path used, if applicable
- `lucida-account` branch
- `lucida-for-docker` branch
- Whether each repository used an existing branch or created a new one
- Files copied into each repository
- Whether changes existed
- Commit hash, if created
- Push success or skipped/no-op status
- Repositories skipped because there were no changes
- Cleanup mode used and clone paths deleted, if applicable
