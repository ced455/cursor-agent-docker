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
# Edit .env: CURSOR_API_KEY, WORKER_REPOSITORY_URL, optionally CURSOR_WORKER_NAME
make docker-build
```

Every day — start or stop the worker:

```bash
make docker-up      # or: docker compose up -d
make docker-down    # or: docker compose down
```

The `.env` file is passed directly to the container (`env_file` in `docker-compose.yml`). Variable names match what the entrypoint reads — no remapping.

| Variable | Required | Description |
| --- | --- | --- |
| `CURSOR_API_KEY` | yes | Personal user API key |
| `WORKER_REPOSITORY_URL` | yes* | Git remote with owner/name (e.g. `https://github.com/owner/repo.git`). Used for Cursor repo identity, **not** the container path. |
| `CURSOR_WORKER_MODE` | no | `remote` (default) or `pool` |
| `CURSOR_WORKER_NAME` | no | Machine name in the dashboard |
| `CURSOR_WORKER_DIR` | no | Workspace path **inside** the container (default `/workspace`) |
| `WORKSPACE_HOST_PATH` | no | Host folder **mounted into** `CURSOR_WORKER_DIR` (compose only) |

\*Skip `WORKER_REPOSITORY_URL` only if `WORKSPACE_HOST_PATH` points at an existing git clone that already has `origin` set.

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
