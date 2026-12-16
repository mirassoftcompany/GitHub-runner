# github-runner

Public build runner for a private project. This repository holds **workflow definitions only** — no
application source code. Each run checks the private repository out with a read-only token, and every
artifact (screenshots, reports, APK) is uploaded **age-encrypted** to the maintainers' public key.
Job logs are public.

Setup: add the Actions secret `PRIVATE_REPO_TOKEN` — a fine-grained token with read-only *Contents*
access to the private repository only.

Run: Actions → choose a workflow → Run workflow (input `ref` = private branch).
Decrypt an artifact: `age -d -i <key> screenshots-linux.tar.gz.age | tar -xz`.
