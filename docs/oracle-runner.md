# Oracle Cloud build server for GitHub (self-hosted runner)

**Why:** GitHub Actions stops running jobs when the account's minutes or
spending limit run out (what happened in November). A *self-hosted runner* is
your own server that GitHub sends the jobs to. Jobs on it use **no GitHub
minutes**. Oracle Cloud's **Always Free** tier includes a strong ARM server
(4 CPU cores, 24 GB memory, 200 GB disk) at no cost, which is plenty for this
project's CI.

**What runs where after this (module J-2):**

| CI job | Where | Switch |
|---|---|---|
| `test`: analyze + every test and battery (the bulk of the minutes) | Oracle server | repository variable `ORACLE_TESTS` = `true` |
| `promote`: moves the **stable** release + tags | Oracle server | same `ORACLE_TESTS` |
| `android` + `bundle`: beta APK, Play bundle | Oracle server **if it can build Android** (step 7), else GitHub | variable `ORACLE_BUILDS` = `true` |
| `ios`: iPhone compile check | GitHub (needs a Mac; Oracle has none) | — |
| `smoke`: Android 14 play-test (real taps, 3★ escape, save across a restart) | Oracle server: Android in a container (K-3, `.github/scripts/redroid.sh`) | same `ORACLE_TESTS`; on GitHub only with `RUN_EMULATOR` = `true` |

Delete a variable (or set it to anything but `true`) and that job goes back to
GitHub's machines at once, so nothing is lost if the server is down.

You need: a credit/debit card for Oracle's identity check (Always Free is not
charged) and about 45 minutes, most of it waiting.

---

## Step 1 — Create the Oracle Cloud account (~10 min)

1. Open **https://www.oracle.com/cloud/free/** → **Start for free**.
2. Fill in the form. **Home region:** pick one close to you. It can't be
   changed later, and Always Free servers live only there.
3. Verify your email and phone and add the card. Oracle places a small
   temporary hold and doesn't charge for Always Free resources.
4. Wait for "Your account is ready" (minutes, sometimes an hour), then sign
   in at **https://cloud.oracle.com**.

**Recommended — upgrade to Pay As You Go:** Billing → Upgrade and Manage
Payment → **Upgrade**.
- **Why:** Oracle reclaims *idle* Always Free servers on free-trial accounts,
  and a build server is idle most of the day.
- **Cost:** Always Free resources stay **free** after upgrading. You only pay
  if you create something beyond the free limits.
- **Cap:** to cap spending, create a **budget** with an alert at $1.

## Step 2 — Create the server (~5 min)

1. Menu ☰ → **Compute → Instances → Create instance**.
2. **Name:** `wiggle-runner`.
3. **Image and shape → Edit:**
   - **Image:** *Change image* → **Canonical Ubuntu** → **24.04** (not
     "Minimal").
   - **Shape:** *Change shape* → **Ampere** → **VM.Standard.A1.Flex** →
     **4 OCPUs**, **24 GB** memory (the whole Always Free allowance).
4. **Networking:** keep the defaults (a new virtual cloud network,
   **Assign a public IPv4 address = Yes**).
5. **Add SSH keys:** **Generate a key pair for me** → **Save private key**.
   Keep the downloaded `.key` file safe; it's your only way in.
6. **Boot volume:** tick **Specify a custom boot volume size** → **100 GB**
   (Always Free covers up to 200 GB in total).
7. **Create.** After about a minute the instance shows **Running**. Copy its
   **Public IP address**.

> **"Out of capacity for shape VM.Standard.A1.Flex"?** Free Ampere servers
> are popular. Try another *Availability domain* (AD-1/2/3) in the Placement
> section, or try again later. After the Pay As You Go upgrade in step 1 it
> almost always works at once.

## Step 3 — Log in to the server (~2 min)

On your computer (Windows PowerShell, macOS/Linux Terminal), in the folder with
the key:

```
chmod 600 ssh-key-*.key          # macOS/Linux only
ssh -i ssh-key-XXXX.key ubuntu@YOUR.PUBLIC.IP
```

Type `yes` the first time. You're in when the prompt says `ubuntu@wiggle-runner`.

## Step 4 — Get a runner token from GitHub (~1 min)

1. GitHub → **Mnrfrank/wiggle-loop** → **Settings → Actions → Runners →
   New self-hosted runner**.
2. Choose **Linux** and **ARM64**.
3. In the *Configure* box, copy the token from the line
   `./config.sh --url … --token XXXXXXXX`. Copy only the token itself.
   It's valid for one hour and works once.

## Step 5 — Install everything on the server (~20 min, automatic)

1. Copy the setup script to the server from **your computer**, in a second
   terminal, inside your clone of the repository (step 3 of
   `docs/firebase-setup.md` shows how to clone it):
   ```
   scp -i ssh-key-XXXX.key tools/oracle/setup-runner.sh ubuntu@YOUR.PUBLIC.IP:~
   ```
2. Back in the **server** terminal:
   ```
   RUNNER_TOKEN=PASTE-THE-TOKEN bash setup-runner.sh --with-playtest
   ```

It installs and sets up, in order (each step prints a `==>` line):

1. system packages and the GitHub CLI;
2. 8 GB of swap if needed;
3. **Flutter 3.47.9** in `/opt/flutter`;
4. the **Android SDK** in `/opt/android-sdk`, plus helpers that let Android's
   x86-only build tools run on the ARM CPU;
5. **Node + Chromium**, for the full local gate;
6. the **GitHub Actions runner** in `~/actions-runner`, as a service that
   starts by itself after a reboot;
7. a self-check.

It ends with *"Done … the runner 'oracle-wiggle-runner' should show Idle"*.
GitHub → Settings → Actions → Runners now lists it with a green **Idle** dot
and the label **oracle**.

> If the token expired (more than 1 hour), get a new one (step 4) and run the
> same command again. Every finished step is skipped.

## Step 6 — Send the test job to the server (~2 min)

1. GitHub → **Settings → Secrets and variables → Actions → Variables → New
   repository variable**: name `ORACLE_TESTS`, value `true`.
2. **Actions → Flutter app (Android + iOS) → Run workflow → Run workflow**.
3. Open the run → the **test** job. Its first lines say
   *"Runner name: oracle-wiggle-runner"* and *"Flutter on the Oracle runner"*
   runs. The whole test suite takes about 3–6 minutes there.

From now on, `test` and `promote` run on your server for every push to
`main` and every pull request.

## Step 7 — Android builds on the server (try it, ~10 min)

Android's build tools are made for Intel/AMD (x86) processors. The script set
up a translator (qemu) so they can run on the free ARM server. Whether a full
APK build works there depends on the Flutter version. Try it:

1. Add the variable `ORACLE_BUILDS` = `true`.
2. **Run workflow** again and watch the **android** job.
   - **Green:** everything except the iPhone check now runs on Oracle. The
     beta APK, the Play bundle and stable promotion all work without GitHub
     minutes. Done.
   - **Red** (e.g. `aapt2` or `gen_snapshot` errors): **delete
     `ORACLE_BUILDS`**. The APK goes back to GitHub's machines (about 8
     minutes a run), while the tests stay on Oracle. Or use an x86 server (see
     below).

**x86 alternative (small cost, everything works):**
- **Shape:** create a second instance with **AMD VM.Standard.E4.Flex**, 2 OCPUs
  and 16 GB (roughly $0.10 per hour while it runs).
- **Setup:** follow steps 3–6 on it with a new token.
- **Cost control:** stop it when you're not building (Instance → Stop). A
  stopped instance costs almost nothing.

## Step 8 — The local gate on the server (optional)

With `--with-playtest`, the server can also run the full local release check
(analyze, every test, the web play-through, the 300-action UI monkey, a release
APK), exactly as Claude runs it:

```
gh auth login                      # once: GitHub.com → HTTPS → log in with a browser code
gh repo clone Mnrfrank/wiggle-loop && cd wiggle-loop
tools/local-release.sh
```

---

## Good to know

- **Billing block vs self-hosted:**
  - When only the *minutes / spending limit* runs out, GitHub still sends
    jobs to self-hosted runners. They're free.
  - If GitHub locks the account for a *failed payment*, it may refuse every
    job, self-hosted included. Only fixing the billing helps then.
  - Until it's fixed, the iPhone check (GitHub's Mac) can't run. So the
    **stable** release still waits, by the release rule in `CLAUDE.md`.
- **Security:**
  - Keep the repository **private**. Never attach a self-hosted runner to a
    public repository, because anyone's pull request could run code on your
    server.
  - The server only makes outgoing connections. Nothing needs to be opened
    except SSH (port 22). For extra safety, limit SSH to your own IP: Networking
    → the VCN → Security List → the port-22 rule → Source CIDR `YOUR.IP/32`.
- **Updates:**
  - Ubuntu installs security updates by itself.
  - The runner updates itself.
  - When the project moves to a new Flutter version, `ensure-flutter.sh`
    switches the server to it on the next run.
- **Health check** (on the server):
  - `sudo ~/actions-runner/svc.sh status` shows whether the runner service is
    up.
  - `df -h` shows free disk; clean up with
    `rm -rf ~/actions-runner/_work/*/*/app/build`.
- **Remove it:** GitHub → Settings → Actions → Runners → the runner → Remove,
  and delete `ORACLE_TESTS` / `ORACLE_BUILDS`. Everything runs on GitHub's
  machines again.

## What changed in the repository (J-2), for reference

- `.github/workflows/flutter-app.yml`:
  - `test` and `promote` run on `[self-hosted, oracle]` when `ORACLE_TESTS` is
    `true`; `android` and `bundle` do the same with `ORACLE_BUILDS`.
  - The GitHub-only setup steps (setup-java, flutter-action) are skipped on the
    server.
- `tools/oracle/setup-runner.sh`: the one-time server setup (step 5).
- `tools/oracle/ensure-flutter.sh`: each job's check that the server has the
  pinned Flutter.
