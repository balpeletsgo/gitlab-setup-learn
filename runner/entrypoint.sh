#!/bin/sh
set -eu

TOKEN_FILE="${RUNNER_TOKEN_FILE:-/run/runner-token/token}"
CONFIG_FILE="${RUNNER_CONFIG_FILE:-/etc/gitlab-runner/config.toml}"
GITLAB_URL="${GITLAB_URL:?GITLAB_URL must be set}"

echo "runner: waiting for authentication token at ${TOKEN_FILE}"
until [ -s "$TOKEN_FILE" ]; do
  sleep 5
done

token="$(cat "$TOKEN_FILE")"
registered_token=""

if [ -f "$CONFIG_FILE" ]; then
  registered_token="$(sed -n 's/^[[:space:]]*token = "\(.*\)"$/\1/p' "$CONFIG_FILE" | head -n 1)"
fi

if [ "$registered_token" != "$token" ]; then
  echo "runner: registering instance runner with ${GITLAB_URL}"
  rm -f "$CONFIG_FILE"
  gitlab-runner register \
    --config "$CONFIG_FILE" \
    --non-interactive \
    --url "$GITLAB_URL" \
    --token "$token" \
    --executor "docker" \
    --docker-image "${RUNNER_DEFAULT_IMAGE:-alpine:latest}" \
    --docker-pull-policy "if-not-present" \
    --docker-privileged \
    --description "${RUNNER_DESCRIPTION:-docker-runner}"
fi

exec gitlab-runner run --config "$CONFIG_FILE" --working-directory /home/gitlab-runner
