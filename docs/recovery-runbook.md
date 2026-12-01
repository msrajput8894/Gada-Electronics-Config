# MongoDB and k3s recovery runbook

## Recovery objectives

| Objective | Proposed target | Status |
| --- | --- | --- |
| Recovery time objective (RTO) | Restore the service within 4 hours of declaring an incident | Proposed; not measured |
| Recovery point objective (RPO) | Restore from a MongoDB backup no older than 24 hours at incident time | Proposed; not measured |

These are learning-project targets, not service guarantees. Do not report them as achieved until a timed recovery drill has been completed and its evidence recorded below.

## Current recovery model and limitations

- The application and k3s infrastructure are described in Git and Terraform in the `Gada-Electronics-DevOps` repository. The k3s cluster is a single EC2 host with a 30 GiB root volume.
- Argo CD and environment configuration are in this repository. [`scripts/bootstrap.sh`](../scripts/bootstrap.sh) installs Argo CD, creates Kubernetes secrets, and applies the GitOps applications.
- MongoDB is a single replica per environment. A CronJob runs `mongodump` nightly at 20:30 UTC (02:00 IST) and uploads a gzip archive to the environment prefix in S3.
- The backup bucket is versioned, server-side encrypted, and configured to expire current objects after 30 days. It is managed in a separate Terraform state from the k3s host; preserve that state and bucket during infrastructure recovery.
- There is no continuous replication or point-in-time recovery. A restore can recover only to a successful dump. The time between backups, backup failures, and dump duration all affect actual data loss.
- Verify that the deployed stale-backup alert fires before the 24-hour RPO target; an alert is a detection aid, not a substitute for checking backup completion and restoreability.
- [`scripts/restore-mongo.sh`](../scripts/restore-mongo.sh) restores with `mongorestore --drop`. It replaces the `gada` database in the selected namespace and requires the operator to type that namespace before continuing.
- The current project has shared stage, preprod, and prod namespaces on one k3s host, not an isolated recovery cluster. A staging restore can measure the MongoDB restore component but cannot safely prove a full host-rebuild RTO. Until a separate recovery environment is available, the end-to-end RTO remains unmeasured.

## Safe drill scope

Run the database restore exercise in `gada-stage` only, with the staging users notified and approval to replace stage data. Never use `gada-prod` for a drill. A production recovery requires an incident owner, a verified backup, and explicit approval before running the destructive restore.

To measure a full rebuild from Git, use a separate disposable recovery account/cluster and isolated Terraform state. Do not destroy or repurpose the existing host or backup bucket for the exercise. Keep `backend.hcl`, Terraform variables, SSH keys, AWS credentials, and Kubernetes credentials outside Git; recover them from the operator's secure store.

The current Terraform defaults use fixed AWS resource names and a single k3s state, so do not point a second apply at the production account/state as a drill. A genuinely isolated account/state and non-conflicting resource names must be prepared and reviewed first.

## Recovery procedure

### 1. Record the incident start and verify backups

Record the UTC incident start (`T0`) before beginning recovery. Confirm AWS identity and list the environment's backups using the operator credentials and configured bucket:

```sh
aws sts get-caller-identity
./scripts/restore-mongo.sh list gada-stage
```

Select the newest archive whose upload and backup job completed successfully. Check the `gada-mongo-backup` Job logs and S3 object metadata; the S3 object timestamp is an approximation of the data cutoff because the dump is taken before upload.

### 2. Rebuild infrastructure from Git, when required

For an approved isolated rebuild, use the existing k3s Terraform state and its secure backend/variable files from `Gada-Electronics-DevOps/infra/envs/k3s`. Review the plan before applying:

```sh
terraform init -backend-config=backend.hcl
terraform plan -out=recovery.tfplan
terraform apply recovery.tfplan
mkdir -p "$HOME/.kube"
terraform output -raw fetch_kubeconfig | bash
export KUBECONFIG="$HOME/.kube/k3s-config"
```

Do not initialize an empty backend or run `terraform destroy`. The backup bucket and its separate Terraform state must remain intact. The instance user data installs k3s; use the resulting public IP with this repository's bootstrap script:

```sh
PUBLIC_IP="$(terraform output -raw public_ip)"
cd /path/to/Gada-Electronics-Config
bash scripts/bootstrap.sh "$PUBLIC_IP"
kubectl get nodes
kubectl -n argocd get applications
```

Wait for the stage MongoDB and app workloads to become ready before restoring data:

```sh
kubectl -n gada-stage rollout status statefulset/mongo --timeout=10m
kubectl -n gada-stage wait --for=condition=Ready pod -l app=gada-app --timeout=10m
```

If an isolated recovery environment is not available, do not apply Terraform or bootstrap against the shared cluster just to produce a timing.

### 3. Restore the selected archive into stage

From this repository, run the guarded restore script with the exact archive name reported by `list`:

```sh
./scripts/restore-mongo.sh restore gada-stage <backup-archive-name>
```

Type `gada-stage` at the confirmation prompt. The restore job downloads the archive from S3, replaces the stage `gada` database, and waits for completion. If it fails, preserve the Job and logs for investigation before retrying.

### 4. Validate service and data

Check the restore Job logs and Kubernetes readiness, then validate the stage application using its configured `stage.<public-ip>.nip.io` host:

```sh
kubectl -n gada-stage get pods,jobs
kubectl -n gada-stage logs job/gada-mongo-restore -c restore --tail=50
curl -fsS "http://stage.${PUBLIC_IP}.nip.io/ready"
```

Complete the synthetic customer journey and confirm expected products/orders are present before declaring recovery complete. Remove the completed restore Job only after evidence has been saved:

```sh
kubectl -n gada-stage delete job gada-mongo-restore
```

## Measuring the objectives

- **RTO:** start at the recorded incident declaration (`T0`); stop only when the rebuilt environment is healthy and the customer journey passes. Record infrastructure provisioning, GitOps reconciliation, database restore, and validation milestones separately. End-to-end RTO is `stop time - T0`.
- **RPO:** record the time the selected archive's dump began/completed and its S3 upload time. Compare the best-supported data cutoff with `T0`; RPO is the age of the recovered data at incident time. If only the object timestamp is available, label the result as an estimate.
- Record any failed backup, missing credentials/state, unexpected manual work, or recovery step that took longer than expected. Update the targets only after reviewing the evidence and repeating the drill.

### Drill results

Leave measurements blank until an actual exercise is performed.

| Drill date (UTC) | Environment | Incident T0 | App validated at | Measured RTO | Backup cutoff / object | Estimated RPO | Evidence and follow-up |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Not run | — | — | — | — | — | — | No isolated recovery environment is currently available |
