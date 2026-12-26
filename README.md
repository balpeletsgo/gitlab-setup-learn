# GitLab DevSecOps Learning Setup

Local GitLab CE + GitLab Runner running with Docker Compose.

## Layout

- `gitlab/` — GitLab CE compose project
- `runner/` — GitLab Runner compose project (Docker executor, Docker-in-Docker ready)

## Prerequisites

- Docker Engine + Compose

## 1. Start GitLab CE

```bash
cd gitlab
cp .env.example .env   # adjust host/ports if needed
docker compose up -d
```

GitLab takes a few minutes to start. Watch progress:

```bash
docker compose logs -f gitlab
```

Get the initial root password:

```bash
docker compose exec gitlab cat /etc/gitlab/initial_root_password
```

The examples below use `localhost`. If GitLab runs on another host, set `GITLAB_EXTERNAL_HOST` in `.env` to that host's IP/hostname and use the same address in the commands instead of `localhost`.

Open `http://localhost:8929` and log in as `root`, then change the password (the initial password file expires after 24 hours).

To also create a non-root user automatically, fill `GITLAB_USER_USERNAME`, `GITLAB_USER_EMAIL`, `GITLAB_USER_NAME`, and `GITLAB_USER_PASSWORD` in `.env` before `docker compose up -d`. The user is created once GitLab is ready; check the log:

```bash
docker compose exec gitlab cat /var/log/gitlab/bootstrap-user.log
```

## 2. Create a project and push

Create a project in GitLab. Add your SSH key under Preferences → SSH Keys, or create a Personal Access Token for HTTP. Then push from your app repo:

```bash
git remote add gitlab ssh://git@localhost:2224/<namespace>/<project>.git
git push gitlab main
```

## 3. Start and register the Runner

Create a project runner in GitLab (Settings → CI/CD → Runners → New project runner) and copy its token.

```bash
cd runner
cp .env.example .env
docker compose up -d

docker compose exec gitlab-runner gitlab-runner register \
  --non-interactive \
  --url "http://<gitlab-host>:8929" \
  --token "<runner-token>" \
  --executor "docker" \
  --docker-image "alpine:latest" \
  --docker-privileged

docker compose restart gitlab-runner
```

Use the same host set as `GITLAB_EXTERNAL_HOST` in `gitlab/.env` — inside the runner container `localhost` refers to the container itself, not the Docker host.

`--docker-privileged` enables Docker-in-Docker for image build jobs. The default job image (`alpine:latest`) is only a fallback — define `image:` explicitly in every job.

## Notes

- Runner mounts the host's Docker socket and spawns job containers; its config lives in the `runner_config` volume.
- GitLab data lives in the named volumes `gitlab_config`, `gitlab_logs`, `gitlab_data`.
- Memory is tuned in `gitlab/docker-compose.yml` (Puma 2 workers, Sidekiq concurrency 10, Prometheus disabled).
- Full reset: `docker compose down -v` in both directories.
