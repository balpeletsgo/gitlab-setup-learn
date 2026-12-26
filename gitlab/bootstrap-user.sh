#!/bin/sh
set -eu

if [ -z "${GITLAB_USER_USERNAME:-}" ] || [ -z "${GITLAB_USER_EMAIL:-}" ] || [ -z "${GITLAB_USER_PASSWORD:-}" ]; then
  echo "bootstrap-user: GITLAB_USER_* not set, skipping user creation"
  exit 0
fi

nohup sh -c '
  attempts=0
  until gitlab-rails runner "puts :ready" >/dev/null 2>&1; do
    attempts=$((attempts + 1))
    if [ "$attempts" -ge 120 ]; then
      echo "bootstrap-user: timed out waiting for GitLab"
      exit 1
    fi
    sleep 5
  done

  gitlab-rails runner - <<"RUBY"
username = ENV["GITLAB_USER_USERNAME"].to_s
email    = ENV["GITLAB_USER_EMAIL"].to_s
name     = ENV["GITLAB_USER_NAME"].to_s
name     = username if name.empty?
password = ENV["GITLAB_USER_PASSWORD"].to_s

if User.exists?(username: username) || User.exists?(email: email)
  puts "bootstrap-user: user #{username} already exists, skipping"
else
  organization = Organizations::Organization.find_by(path: "default") || Organizations::Organization.first

  result = Users::CreateService.new(nil,
    username: username,
    email: email,
    name: name,
    password: password,
    password_confirmation: password,
    skip_confirmation: true,
    organization_id: organization&.id
  ).execute

  if result.success?
    user = result.payload[:user]
    puts "bootstrap-user: created user #{user.username} (id=#{user.id})"
  else
    warn "bootstrap-user: failed: #{result.message}"
  end
end
RUBY
' > /var/log/gitlab/bootstrap-user.log 2>&1 &
