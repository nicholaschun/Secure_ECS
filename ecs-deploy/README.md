# ECS Deploy – Terraform

This Terraform module provisions a **three-tier-style** AWS setup: VPC with public and private subnets, an Application Load Balancer (ALB), and an ECS Fargate service running your container. Traffic flows from the internet → ALB (public) → ECS tasks (private subnets). Outbound internet from tasks goes through a NAT instance.

## Architecture Overview

- **VPC** with public and private subnets across two availability zones
- **NAT instance** (t3.nano) in a public subnet for outbound traffic from private subnets (cost-effective alternative to NAT Gateway)
- **Application Load Balancer** in public subnets with HTTPS (ACM) and HTTP→HTTPS redirect
- **ECS Fargate** service in private subnets; tasks receive traffic only from the ALB
- **Auto Scaling** for the ECS service (1–3 tasks, scaling on CPU > 75%)
- **CloudWatch** log group for container logs

## Prerequisites

1. **Terraform**  
   - Version **>= 1.0** (see `terraform` block in `main.tf`).  
   - Install: [terraform.io/downloads](https://www.terraform.io/downloads) or `brew install terraform`.

2. **AWS credentials**  
   - Configured for the account and region you will use (e.g. `us-east-1`).  
   - Options:
     - **AWS CLI**: `aws configure` (uses `~/.aws/credentials` and `AWS_PROFILE` if set).
     - **Environment**: `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, and optionally `AWS_REGION`.
   - The credentials must have permissions to create VPCs, subnets, security groups, ALB, ECS (cluster, service, task definition), IAM roles/policies, CloudWatch log groups, EC2 (for the NAT instance), and ACM (read for certificate ARN).

3. **Docker image**  
   - Your app image must be in an ECR (or other) repository that ECS can pull.  
   - Set `container_image` (e.g. `123456789012.dkr.ecr.us-east-1.amazonaws.com/my-repo:latest`).

4. **ACM certificate**  
   - An existing certificate in the same region as the ALB, for the domain you will point at the ALB.  
   - Set `acm_certificate_arn` in your variables.

## Variables

| Variable | Description | Default |
|----------|-------------|---------|
| `aws_region` | AWS region for all resources | `us-east-1` |
| `project_name` | Name prefix for resources (e.g. ECS cluster, ALB, security groups) | `one-africa-main-staging` |
| `vpc_cidr` | CIDR for the VPC | `10.0.0.0/16` |
| `public_subnet_cidrs` | CIDRs for public subnets (2) | `["10.0.1.0/24", "10.0.2.0/24"]` |
| `private_subnet_cidrs` | CIDRs for private subnets (2) | `["10.0.3.0/24", "10.0.4.0/24"]` |
| `container_image` | Full Docker image URI for the ECS task | `one-africa-main-staging` |
| `container_port` | Port the container listens on | `3000` |
| `acm_certificate_arn` | ARN of the ACM certificate for the ALB HTTPS listener | *(see variables.tf)* |

You can override these via `terraform.tfvars`, `-var` / `-var-file`, or environment variables (`TF_VAR_<name>`).

## Quick Start

### 1. Clone and enter the module

```bash
cd ecs-deploy
```

### 2. Create your variable file

Copy the example and edit with your values:

```bash
cp terraform.tfvars.example terraform.tfvars
```

Edit `terraform.tfvars` and set at least:

- `project_name` – e.g. `my-app-staging`
- `container_image` – full ECR (or other) image URI, e.g. `123456789012.dkr.ecr.us-east-1.amazonaws.com/my-repo:latest`
- `container_port` – port your app listens on (e.g. `3000`)
- `acm_certificate_arn` – ARN of your ACM certificate in the same region as `aws_region`

Example:

```hcl
aws_region          = "us-east-1"
project_name        = "my-app-staging"
container_image     = "123456789012.dkr.ecr.us-east-1.amazonaws.com/my-repo:latest"
container_port      = 3000
acm_certificate_arn = "arn:aws:acm:us-east-1:123456789012:certificate/xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
```

**Important:** Add `terraform.tfvars` to `.gitignore` if it contains secrets or account-specific data (the repo’s `.gitignore` may already ignore it).

### 3. Initialize Terraform

```bash
terraform init
```

This downloads the AWS provider (~> 5.0) and prepares the working directory.

### 4. Review the plan

```bash
terraform plan
```

Inspect the resources that will be created or changed. Fix any variable or provider errors before applying.

### 5. Apply

```bash
terraform apply
```

Type `yes` when prompted, or use `terraform apply -auto-approve` in automation (use with care).

### 6. Get outputs

After a successful apply:

```bash
terraform output
```

Useful outputs:

- **`alb_dns_name`** – ALB DNS name (e.g. `my-app-staging-alb-xxxxx.us-east-1.elb.amazonaws.com`). Create a CNAME (or alias) in your DNS pointing your domain to this name to use your ACM certificate.
- **`ecs_cluster_name`** – ECS cluster name (for AWS console or CLI).
- **`ecs_service_name`** – ECS service name (for console/CLI and log group).

## Post-Deploy

### DNS and HTTPS

1. In your DNS provider, create a CNAME (or Route 53 alias) from your domain (e.g. `app.example.com`) to the value of `alb_dns_name`.
2. Ensure your ACM certificate covers that domain (and is in the same region as the ALB).

### Viewing logs

Container logs go to CloudWatch:

- **Log group:** `/ecs/<project_name>` (e.g. `/ecs/my-app-staging`).
- In AWS Console: **CloudWatch → Log groups** → open that group and browse log streams.

### Updating the app (new image)

1. Build and push a new image to your registry (e.g. ECR) with a new tag or `latest`.
2. If you use a fixed tag (e.g. `:v2`), update `container_image` in `terraform.tfvars` (or the variable you use).
3. Run:

   ```bash
   terraform apply -auto-approve
   ```

   ECS will roll out new tasks with the updated image. To force a new deployment without Terraform changes:

   ```bash
   aws ecs update-service --cluster <ecs_cluster_name> --service <ecs_service_name> --force-new-deployment
   ```

### Scaling

The ECS service is configured to scale between 1 and 3 tasks based on CPU (target 75%). Adjust `min_capacity` / `max_capacity` in `ecs.tf` (`aws_appautoscaling_target`) and optionally the scaling policy if you want different behavior.

## Destroying resources

To remove all created resources:

```bash
terraform destroy
```

Review the plan and confirm. Destroy order is handled by Terraform (e.g. service → cluster → ALB → security groups → subnets → VPC). If something fails (e.g. ENI still in use), retry after a short wait or fix the dependency in the console.

## File layout

| File | Purpose |
|------|--------|
| `main.tf` | Provider, VPC, subnets, Internet Gateway, NAT instance, route tables |
| `alb.tf` | Application Load Balancer, target group, HTTP/HTTPS listeners |
| `ecs.tf` | ECS cluster, task definition, service, IAM roles, auto scaling, CloudWatch log group |
| `security_groups.tf` | Security groups for ALB and ECS tasks |
| `rds.tf` | Reserved for RDS (currently empty) |
| `variables.tf` | Variable declarations and defaults |
| `outputs.tf` | `alb_dns_name`, `ecs_cluster_name`, `ecs_service_name` |
| `terraform.tfvars.example` | Example variable values; copy to `terraform.tfvars` and edit |

## Notes

- **NAT instance:** This setup uses a small NAT instance (t3.nano) instead of a NAT Gateway to reduce cost. For higher throughput or availability, you can replace it with a NAT Gateway in `main.tf`.
- **RDS:** `rds.tf` is present but does not create resources yet. When you add a database, place RDS in the private subnets and allow the ECS security group to reach the RDS security group; you can pass the RDS endpoint into the task definition via environment variables or Secrets Manager.
- **State:** By default, state is stored locally in `terraform.tfstate`. For team or CI use, configure a remote backend (e.g. S3 + DynamoDB) in the `terraform` block in `main.tf`.
