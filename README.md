# github-runner

Public build runner for a private project. This repository holds **workflow definitions only** — no
application source code. Each run checks the private repository out with a read-only token, and every
artifact (screenshots, reports, APK) is uploaded **age-encrypted** to the maintainers' public key.
Job logs are public.

Setup: add the Actions secret `PRIVATE_REPO_TOKEN` — a fine-grained token with read-only *Contents*
access to the private repository only.

Run: Actions → choose a workflow → Run workflow (input `ref` = private branch).
Decrypt an artifact: `age -d -i <key> screenshots-linux.tar.gz.age | tar -xz`.

`web-phones.yml` checks the web app on an Android emulator (Chrome) and the newest iPhone Pro Max simulator (Safari),
in the browser and opened from the home screen (`web-check/`). Input `also` adds a second age recipient for its
screenshots, so a working session can read them with its own key.

`mac-remote.yml` keeps a macOS machine up (default 2 hours, most 5.5) and shows its screen in any browser, Windows
included: the Mac's own Screen Sharing through noVNC, behind a password page, on a temporary Cloudflare link
(no account). The iPhone Pro Max simulator is open on it with the web app. Before the first use, set the repository
secret `MAC_VNC_PASSWORD` (Settings → Secrets and variables → Actions). The run's summary shows the link; sign in as
`mac` with that password; noVNC then asks for a password only: its first 8 characters. Cancel the run to stop it early. With the secret `TAILSCALE_TOKEN` (a Tailscale auth key) the Mac joins that Tailscale network as `elmalek-mac` instead of the Cloudflare link.
