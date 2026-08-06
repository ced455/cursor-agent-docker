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

```bash
cp .env.example .env
# Edit .env: set CURSOR_API_KEY to your personal user API key and WORKER_REPOSITORY_URL

make docker-build
make docker-run
```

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
