#!/bin/sh
set -eu

if [ -z "${GITLAB_GROUP:-}" ] && [ -z "${GITLAB_PROJECT:-}" ]; then
  echo "bootstrap: GITLAB_GROUP and GITLAB_PROJECT not set, skipping"
  exit 0
fi

mkdir -p /run/runner-token
chown git:git /run/runner-token 2>/dev/null || true
chmod 0700 /run/runner-token

nohup sh -c '
  attempts=0
  until gitlab-rails runner "puts :ready" >/dev/null 2>&1; do
    attempts=$((attempts + 1))
    if [ "$attempts" -ge 120 ]; then
      echo "bootstrap: timed out waiting for GitLab"
      exit 1
    fi
    sleep 5
  done

  gitlab-rails runner - <<"RUBY"
root = User.find_by_username("root")
group_path = ENV["GITLAB_GROUP"].to_s
project_path = ENV["GITLAB_PROJECT"].to_s
organization = Organizations::Organization.find_by(path: "default") || Organizations::Organization.first

settings = ApplicationSetting.find_or_create_without_cache
if settings.auto_devops_enabled
  settings.update!(auto_devops_enabled: false)
  Gitlab::CurrentSettings.expire_current_application_settings
  puts "bootstrap: disabled Auto DevOps by default"
else
  puts "bootstrap: Auto DevOps already disabled by default"
end

if root.nil?
  warn "bootstrap: root user not found"
elsif group_path.empty?
  warn "bootstrap: GITLAB_GROUP is empty"
else
  group = Group.find_by_full_path(group_path)

  if group
    puts "bootstrap: group #{group.full_path} already exists"
  else
    result = Groups::CreateService.new(root,
      name: group_path,
      path: group_path,
      visibility_level: Gitlab::VisibilityLevel::PRIVATE,
      organization_id: organization&.id
    ).execute

    if result.success?
      group = result.payload[:group]
      puts "bootstrap: created group #{group.full_path} (id=#{group.id})"
    else
      warn "bootstrap: failed to create group: #{result.message}"
    end
  end

  if group && !project_path.empty?
    project = Project.find_by_full_path("#{group.full_path}/#{project_path}")

    if project
      puts "bootstrap: project #{project.full_path} already exists"
    else
      project = Projects::CreateService.new(root,
        name: project_path,
        path: project_path,
        namespace_id: group.id,
        visibility_level: Gitlab::VisibilityLevel::PRIVATE
      ).execute

      if project.persisted?
        puts "bootstrap: created project #{project.full_path} (id=#{project.id})"
      else
        warn "bootstrap: failed to create project: #{project.errors.full_messages.join(", ")}"
      end
    end
  end

  runner_description = ENV["GITLAB_RUNNER_DESCRIPTION"].to_s.strip
  runner_description = "docker-runner" if runner_description.empty?
  runner = Ci::Runner.instance_type.find_by(description: runner_description)

  if runner
    puts "bootstrap: instance runner #{runner_description} already exists (id=#{runner.id})"
  else
    result = Ci::Runners::CreateRunnerService.new(
      user: root,
      params: {
        runner_type: "instance_type",
        description: runner_description,
        run_untagged: true
      }
    ).execute

    if result.success?
      runner = result.payload[:runner]
      puts "bootstrap: created instance runner #{runner_description} (id=#{runner.id})"
    else
      warn "bootstrap: failed to create instance runner: #{result.message}"
    end
  end

  if runner
    token = runner.token.to_s

    if token.empty?
      warn "bootstrap: instance runner #{runner_description} has no authentication token"
    else
      token_dir = "/run/runner-token"
      Dir.mkdir(token_dir) unless Dir.exist?(token_dir)
      token_path = File.join(token_dir, "token")
      File.write(token_path, token)
      File.chmod(0600, token_path)
      puts "bootstrap: wrote runner authentication token to #{token_path}"
    end
  end
end
RUBY
' > /var/log/gitlab/bootstrap.log 2>&1 &
