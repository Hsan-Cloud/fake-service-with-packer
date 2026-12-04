# HelloCloudBank Fake Services: Packer AMI Builder

Builds three Ubuntu 24.04 AMIs on AWS with [Packer](https://developer.hashicorp.com/packer). Each AMI runs [`nicholasjackson/fake-service`](https://github.com/nicholasjackson/fake-service) as a **systemd service** that starts on boot.

| Service | Port | Upstream |
|---|---|---|
| `customer-profile` | 9091 | Internal ALB → account (port 9092) |
| `account` | 9092 | none |
| `statement` | 9093 | none |

```
client → customer-profile (:9091) → internal ALB → account (:9092)

statement (:9093)   ← standalone
```

## Project structure

```
.
├── fake-services.pkr.hcl            # plugins, service map, sources, build
├── variables.pkr.hcl                # variable declarations and defaults
├── variables.pkrvars.hcl   # your values (auto-loaded by Packer)
└── README.md
```


## 1. Build

Run all commands from the project folder.

```bash
# Download the Amazon plugin (once)
packer init .

# Format and validate
packer fmt .
packer validate .

# Build ONE service first (cheaper test)
packer build -only='fake-services.amazon-ebs.account' .

# Build all three (runs in parallel)
packer build .
```


## 2. Verify

**Check the AMIs exist:**

```bash
aws ec2 describe-images \
  --owners self \
  --region ap-northeast-1 \
  --filters "Name=name,Values=hello-cloud-*" \
  --query 'Images[].[ImageId,Name,CreationDate]' \
  --output table
```


**On the instance** (SSH in):

```bash
systemctl status account
journalctl -u account -f
cat /etc/fake-service/env
```

> `customer-profile` calls the upstream ALB. Until the ALB and its target group exist, requests to it return an upstream error. This is expected.

## 6. Clean up ("destroy")

Packer has **no `destroy` command**. The build VM is terminated automatically after each build, but the **AMIs and their snapshots stay in your account and cost money until you delete them**.

### Delete AMIs and snapshots

```bash
export REGION=ap-northeast-1

# 1. List what will be deleted
aws ec2 describe-images --owners self --region $REGION \
  --filters "Name=name,Values=hello-cloud-*" \
  --query 'Images[].[ImageId,Name]' --output table

# 2. Delete one AMI together with its snapshots
aws ec2 deregister-image --image-id ami-xxxxxxxxxxxxxxxxx \
  --delete-associated-snapshots --region $REGION

# 3. Or delete ALL matching AMIs
for ID in $(aws ec2 describe-images --owners self --region $REGION \
  --filters "Name=name,Values=hello-cloud-*" \
  --query 'Images[].ImageId' --output text); do
  aws ec2 deregister-image --image-id "$ID" \
    --delete-associated-snapshots --region $REGION
done
```


## Troubleshooting

| Problem | Fix |
|---|---|
| `Unsupported argument` or `variable not declared` | Make sure all three files are in the same folder and you run `packer` with `.` |
| `Error: Unknown plugin` | Run `packer init .` |
| `UnauthorizedOperation` | Your IAM user or role lacks EC2 permissions. See the [Packer IAM docs](https://developer.hashicorp.com/packer/integrations/hashicorp/amazon#iam-task-or-instance-role) |
| `No default VPC` | Add `vpc_id` and `subnet_id` to each `source` block |
| `curl` returns 404 in the build | Check the tag and zip name on the [fake-service releases page](https://github.com/nicholasjackson/fake-service/releases) |
| SSH timeout during build | Check the region, internet access for the subnet, and that the subnet assigns public IPs |
| `exec format error` on the instance | Wrong CPU architecture. Use an amd64 AMI with a `linux_amd64` binary (or arm64 with both) |
| AMI name already exists | Names include `{{timestamp}}`, so this usually means an old definition. Re-run `packer build` |
| Upstream error from `customer-profile` | The internal ALB is missing, unhealthy, or blocked by security groups |

