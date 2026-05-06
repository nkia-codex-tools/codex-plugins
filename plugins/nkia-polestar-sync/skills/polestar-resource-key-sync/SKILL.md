---
name: polestar-resource-key-sync
description: Use this skill only for registering Polestar resource keys by copying a user-provided TSV into lucida-account as message-resource.tsv, running ./gradlew cmp, and committing the generated messages_ko_kr.properties, messages_en_us.properties, and messages_ja_jp.properties. Trigger on Polestar 리소스 키 등록, Polestar resource key 등록, Polestar message-resource.tsv 반영, or Polestar 메시지 리소스 반영.
---

# Polestar Resource Key Sync

## Trigger Gate

Use this skill only when the request clearly says Polestar resource key or `message-resource.tsv` sync.

Strong triggers include:

- `Polestar 리소스 키 등록해줘`
- `Polestar resource key 등록해줘`
- `Polestar message-resource.tsv 반영해줘`
- `Polestar 메시지 리소스 반영해줘`
- `Polestar messages_ko_kr.properties 반영해줘`
- `Polestar account 리소스 등록해줘`

Do not use this skill for generic requests such as `리소스 키 등록해줘`, `리소스 추가해줘`, `메시지 수정해줘`, or `properties 수정해줘`. Ask: `Polestar 리소스 키 TSV 반영 작업을 말하는 건가요?`

Keep this skill separate from `polestar-function-menu-sync`. Both may touch `lucida-account`, but function/menu TSV sync is a direct TSV copy workflow, while this skill runs Gradle and commits generated message properties.

## Required Inputs

Require both inputs before changing files:

- Resource TSV local path. Copy it into `lucida-account` as `message-resource.tsv` regardless of its original filename.
- `lucida-account` branch name.

Do not use a default branch name. If the branch is unclear, ask before changing files.

## Parse Paths

Parse natural-language local file paths carefully. Treat a full quoted string as one path, including Korean text, spaces, parentheses, hyphens, and dots. Never split paths on spaces.

Common labels:

- `리소스 파일 위치`
- `message-resource.tsv 파일은 아래야`
- `리소스 TSV는 여기야`
- `resource key 파일 위치`

Rules:

- Use the user-provided local TSV path exactly. Do not guess paths.
- Stop if the TSV file does not exist or is empty.
- If Codex cannot read the path, tell the user to copy it into the workspace or allow that directory when running Codex.
- Do not modify TSV contents.
- Native Windows may use `C:\Users\...`; Git Bash may need `/c/Users/...`; WSL may need `/mnt/c/Users/...`.

## Repository

Repository and target files:

- `https://cims2.nkia.net:8443/gitlab/lucida-account.git`
  - Input TSV destination: `src/test/resources/message-resource.tsv`
  - Generated properties:
    - `src/main/resources/META-INF/messages_ko_kr.properties`
    - `src/main/resources/META-INF/messages_en_us.properties`
    - `src/main/resources/META-INF/messages_ja_jp.properties`

Use local Git credentials only. Never store GitLab credentials, passwords, tokens, cookies, or SSH private keys in this skill or its scripts. If clone, fetch, or push authentication fails, tell the user to configure local Git authentication and stop. Do not ask the user to paste credentials into a prompt.

## Preferred Script

Prefer the bundled script:

```bash
./scripts/sync-polestar-resource-key.sh \
  --account-branch feature/account-polestar-resource \
  --resource-file "C:\Users\jykim\Downloads\POLESTAR 10 리소스 키_v10.x - message-resource.tsv" \
  --workdir "/c/tmp/polestar-resource-key-sync-work-20260504-153000" \
  --cleanup-on-success
```

From outside the skill directory, run the script by absolute path:

```bash
"/path/to/polestar-resource-key-sync/scripts/sync-polestar-resource-key.sh" ...
```

The script clones or reuses `lucida-account` under `polestar-resource-key-sync-work` in the current working directory unless `--workdir` is supplied.

For one-time sync work, prefer a fresh temporary workdir such as `/c/tmp/polestar-resource-key-sync-work-20260504-153000` and pass `--cleanup-on-success`. Cleanup removes only repository directories cloned by the current script run after the repository finishes successfully. It does not delete existing local checkouts.

## Manual Workflow

Branch processing:

1. Stop if the local checkout has uncommitted changes.
2. Run `git fetch origin`.
3. If the requested branch exists on `origin`, check it out from the remote branch.
4. If the requested branch does not exist on `origin`, verify `origin/develop` exists and create a new branch from `origin/develop`.
5. Existing remote branch push: `git push origin <branch>`.
6. New branch push: `git push -u origin <branch>`.
7. Never force push.

Resource workflow:

1. Verify the resource TSV exists and is non-empty.
2. Clone or reuse `lucida-account`.
3. In `lucida-account`, checkout/create the requested branch.
4. Copy the user TSV to `src/test/resources/message-resource.tsv`.
5. Run `./gradlew cmp` from the `lucida-account` root. In Windows-native contexts, if that fails because of shell invocation, try `.\gradlew cmp` or Git Bash.
6. Stop if `./gradlew cmp` fails.
7. Verify these files exist after `./gradlew cmp`:
   - `src/main/resources/META-INF/messages_ko_kr.properties`
   - `src/main/resources/META-INF/messages_en_us.properties`
   - `src/main/resources/META-INF/messages_ja_jp.properties`
8. Show `git status --short` and `git diff --stat`.
9. Stage only:
   - `src/test/resources/message-resource.tsv`
   - `src/main/resources/META-INF/messages_ko_kr.properties`
   - `src/main/resources/META-INF/messages_en_us.properties`
   - `src/main/resources/META-INF/messages_ja_jp.properties`
10. Commit with `chore(account): update Polestar message resources` if staged changes exist; otherwise do not commit.
11. Push if a commit was created.

## Validation Rules

- Stop if `./gradlew cmp` fails.
- Stop if any required generated properties file does not exist after `./gradlew cmp`.
- Never manually merge TSV contents into properties.
- Treat `lucida-account`'s `./gradlew cmp` output as the only source for message properties.
- Never run `git add .`.

## Final Response

Summarize:

- Resource TSV path used
- `lucida-account` branch
- Whether the repository used an existing branch or created a new one
- Whether `./gradlew cmp` succeeded
- Files copied or updated in `lucida-account`
- Whether changes existed
- Commit hash, if created
- Push success or skipped/no-op status
- Repository skipped because there were no changes, if applicable
- Cleanup mode used and clone path deleted, if applicable
