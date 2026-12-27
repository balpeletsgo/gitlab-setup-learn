# GitLab DevSecOps Learning Setup

Local GitLab CE + GitLab Runner running with Docker Compose.

## Layout

- `docker-compose.yml` — root stack that includes both component compose files
- `gitlab/` — GitLab CE compose model
- `runner/` — GitLab Runner compose model (Docker executor, Docker-in-Docker ready)

## Prerequisites

- Docker Engine + Compose

## 1. Start GitLab CE and the Runner

Copy both component env files (each included stack reads its own `.env`):

```bash
cp gitlab/.env.example gitlab/.env   # adjust host/ports if needed
cp runner/.env.example runner/.env   # set GITLAB_URL to the same host as GITLAB_EXTERNAL_HOST
docker compose up -d
```

The root `docker-compose.yml` includes both component stacks, so one Compose command runs GitLab CE and the runner together. If you previously started the stacks from their own directories, stop them once first:

```bash
(cd gitlab && docker compose down)
(cd runner && docker compose down)
```

GitLab takes a few minutes to start. Watch progress:

```bash
docker compose logs -f gitlab
```

`GITLAB_ROOT_PASSWORD` in `gitlab/.env` sets the `root` password on first database initialisation (it must pass GitLab's weak-password check). On startup, Auto DevOps is disabled by default, a group and project from `.env` (`GITLAB_GROUP`, `GITLAB_PROJECT` — defaults `learning` / `sample-app`) are created automatically, together with an instance runner (`GITLAB_RUNNER_DESCRIPTION` — default `docker-runner`). The runner authentication token is written to the shared `gitlab_runner_token` volume. Check the log:

```bash
docker compose exec gitlab cat /var/log/gitlab/bootstrap.log
```

The examples below use `localhost`. If GitLab runs on another host, set `GITLAB_EXTERNAL_HOST` in `gitlab/.env` and `GITLAB_URL` in `runner/.env` to that host's IP/hostname and use the same address in the commands instead of `localhost`.

Open `http://localhost:8929` and log in as `root` with the password from `GITLAB_ROOT_PASSWORD`.

## 2. Push your app into the scaffolded project

The project `<group>/<project>` (default `learning/sample-app`) is created as an empty repository. Add your SSH key under Preferences → SSH Keys, or create a Personal Access Token for HTTP. Then push from your app repo:

```bash
git remote add gitlab ssh://git@localhost:2224/<group>/<project>.git
git push gitlab main
```

## 3. Automatic Runner

The GitLab container creates the instance runner and writes its authentication token to the shared `gitlab_runner_token` volume. The runner container waits for that token, registers itself automatically on first start, and restarts with the existing config. No manual runner creation or registration is needed.

```bash
docker compose logs -f gitlab-runner
```

The default job image (`alpine:latest`, override with `RUNNER_DEFAULT_IMAGE`) is only a fallback — define `image:` explicitly in every job. `--docker-privileged` enables Docker-in-Docker for image build jobs.

If the runner's existing config has a different token (for example after resetting GitLab with `docker compose down -v`), the entrypoint replaces it and registers again. Verify the runner is online in Admin Area → CI/CD → Runners.

## Notes

- Runner mounts the host's Docker socket and spawns job containers; its config lives in the named volume `runner_config`.
- GitLab data lives in the named volumes `gitlab_config`, `gitlab_logs`, `gitlab_data`; the shared token volume is `gitlab_runner_token`.
- Memory is tuned in `gitlab/docker-compose.yml` (Puma 1 worker with 1-4 threads, Sidekiq concurrency 4, KAS and Prometheus disabled).
- Full reset: `docker compose down -v` from the repository root.
