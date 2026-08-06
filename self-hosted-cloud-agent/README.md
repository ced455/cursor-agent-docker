# Self-Hosted Cloud Agents Lab

This repository demonstrates how to run Cursor Cloud Agents on customer-managed infrastructure. Cursor still handles orchestration, model inference, and the Cloud Agents experience, while workers run inside your environment to clone repos, run commands, edit files, execute builds/tests, and reach internal services.

Workers connect outbound to Cursor over HTTPS. No inbound access to the worker is required.

## Worker modes

The shared Docker image supports two modes via `CURSOR_WORKER_MODE`:

| Mode | Env | API key | Plan | Use case |
| --- | --- | --- | --- | --- |
| `remote` (default) | `CURSOR_WORKER_MODE=remote` | [Personal user API key](https://cursor.com/dashboard/api) | Any | One machine per user (My Machines). Shows up in [cursor.com/agents](https://cursor.com/agents). |
| `pool` | `CURSOR_WORKER_MODE=pool` | Service account API key | Enterprise | Centrally managed worker pools for a team. |

### Quick start without Enterprise (remote / My Machines)

One-time setup:

```bash
cp .env.example .env
# Edit .env:
#   CURSOR_API_KEY=...           (Cursor personal API key)
#   WORKER_REPOSITORY_URL=...    (e.g. https://github.com/ced455/Ground-Pilot.git)
#   GITHUB_TOKEN=...             (required for private repos — https://github.com/settings/tokens)
make docker-build
```

On first start, the entrypoint **clones the repository** into `/workspace` (Docker named volume by default). For private repos, `GITHUB_TOKEN` is required — this is separate from `CURSOR_API_KEY`.

Every day — start or stop the worker:

```bash
make docker-up      # or: docker compose up -d
make docker-down    # or: docker compose down
```

The `.env` file is passed directly to the container (`env_file` in `docker-compose.yml`). Variable names match what the entrypoint reads — no remapping.

| Variable | Required | Description |
| --- | --- | --- |
| `CURSOR_API_KEY` | yes | Cursor personal user API key |
| `WORKER_REPOSITORY_URL` | yes | Git remote to clone (e.g. `https://github.com/owner/repo.git`) |
| `GITHUB_TOKEN` | private repos | GitHub PAT with `repo` scope |
| `CURSOR_WORKER_MODE` | no | `remote` (default) or `pool` |
| `CURSOR_WORKER_NAME` | no | Machine name in the dashboard |
| `WORKER_GIT_BRANCH` | no | Branch to clone (default `main`) |
| `CURSOR_WORKER_DIR` | no | Workspace path **inside** the container (default `/workspace`) |
| `WORKSPACE_VOLUME` | no | Docker volume name (default `cursor-workspace`) or host path bind mount |

Skip auto-clone by bind-mounting an existing checkout: `WORKSPACE_VOLUME=/path/to/local/clone`.

For AWS/Terraform targets (`make ec2-*`, `make ecr-*`), copy `.env.aws.example` to `.env.aws`.

The worker registers under your Cursor account. Select it from the environment dropdown at [cursor.com/agents](https://cursor.com/agents), or trigger it with `worker=<name>` from Slack/GitHub/Linear.

Docs: [My Machines](https://cursor.com/docs/cloud-agent/self-hosted-guides/my-machines)

### Enterprise pool workers

Set `CURSOR_WORKER_MODE=pool` and use a service account API key. See [Self-Hosted Pool](https://cursor.com/docs/cloud-agent/self-hosted-guides/pool).

## Infrastructure Guides

| Infrastructure | General README | Implementation README |
| --- | --- | --- |
| EC2 + Docker | [`ec2/README.md`](ec2/README.md) | [`ec2/terraform/README.md`](ec2/terraform/README.md) |
| ECS/Fargate | [`ecs/README.md`](ecs/README.md) | [`ecs/terraform/README.md`](ecs/terraform/README.md) |
| EKS + Helm | [`eks/README.md`](eks/README.md) | [Official Kubernetes guide](https://cursor.com/docs/cloud-agent/self-hosted-guides/kubernetes) |

Use the general READMEs for architecture, trade-offs, validation expectations, and troubleshooting. Use the implementation READMEs when you need copy-paste setup commands.

- EC2 + Docker is the smallest footprint and runs one worker container on one host.
- ECS/Fargate is the AWS-native service path with CloudWatch metrics and ECS Service Auto Scaling.
- EKS + Helm is the Kubernetes path, documented in the official [Kubernetes deployment guide](https://cursor.com/docs/cloud-agent/self-hosted-guides/kubernetes), which covers the Cursor worker-set controller, `WorkerDeployment` resources, scaling, and rolling updates.
