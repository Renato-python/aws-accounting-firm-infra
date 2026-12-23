@'
# AWS Accounting Firm Infrastructure (`aws-accounting-firm-infra`)

Production-inspired AWS cloud infrastructure built with **Terraform** to host a secure, private accounting environment running **QuickBooks Desktop Enterprise 24** on Windows Server, accessible exclusively through hardened private networking and **AWS Systems Manager (SSM)**.

---

## Architecture Overview

```text
                        +-----------------------------------+

                        |        AWS Cloud (us-east-1)      |
                        |                                   |
   [Accountant / Admin] |   +---------------------------+   |

           |            |   |       Public Subnet       |   |
     SSH / OpenVPN      |   |  +---------------------+  |   |
           +------------+-->|  |  EC2 VPN / Bastion  |  |   |

                        |   |  |  Gateway (Linux)    |  |   |
                        |   |  +----------+----------+  |   |
                        |   +-------------|-------------+   |
                        |                 |                 |
                        |         Private Routing           |
                        |                 |                 |
                        |   +-------------v-------------+   |
                        |   |      Private Subnet       |   |
                        |   |  +---------------------+  |   |
                        |   |  | Windows Server 2022 |  |   |
                        |   |  | QuickBooks Ent. 24  |  |   |
                        |   |  +----------+----------+  |   |
                        |   +-------------|-------------+   |
                        |                 |                 |
                        |        IAM Instance Profile       |
                        |                 |                 |
                        |   +-------------v-------------+   |
                        |   |   Private S3 Bucket &     |   |
                        |   |   AWS Systems Manager     |   |
                        |   +---------------------------+   |
                        +-----------------------------------+
```

### Key Components
* **Network Isolation (`network.tf`):** Custom VPC segmented into public and private subnets with controlled egress via NAT Gateway.
* **Security & Access Control (`security.tf`):** Zero public RDP exposure (`3389` blocked from the internet). Administrative and user access is enforced via **AWS SSM Session Manager** port forwarding or an **SSH/VPN Bastion Gateway**.
* **Compute & Application Tier (`compute.tf`):**
  * **Application Server:** Windows Server EC2 instance (`t3.medium`) deployed in a private subnet hosting QuickBooks Enterprise 24.
  * **Gateway / Bastion:** Linux EC2 instance (`t3.micro`) handling encrypted tunneling and SFTP/VPN entry.
* **Automated Software Provisioning (`scripts/install-quickbooks.ps1`):** Custom `AWS-RunPowerShellScript` SSM Document that pulls the installer from a private Amazon S3 bucket, extracts the InstallShield wrapper, and executes an unattended installation.
* **Data Protection (`backup.tf`):** Automated EBS snapshot lifecycle / backup policies to protect company accounting files (`.QBW`).

---

## Repository Structure

```text
aws-accounting-firm-infra/
├── backup.tf                      # Automated backup & snapshot policies
├── compute.tf                     # EC2 instances & AWS SSM Document definitions
├── network.tf                     # VPC, subnets, route tables, and NAT Gateway
├── security.tf                    # Security Groups & IAM roles (S3 + SSM)
├── scripts/
│   └── install-quickbooks.ps1     # Unattended QuickBooks Enterprise PowerShell installer
└── .gitignore                     # Excludes local state, PEM keys, and provider binaries
```

---

## Engineering Highlights & Troubleshooting

Deploying legacy desktop accounting software on headless cloud servers introduces unique automation challenges:
1. **Self-Extracting Wrapper Bypass:** The vendor `.exe` acts as a GUI self-extractor rather than a direct MSI installer. Extracting the payload prior to execution prevents Session 0 hangs in AWS SSM.
2. **InstallShield Silent Flags:** Passing lowercase `/s /v"/qn /norestart ..."` along with trial product/license properties (`QB_LICENSENUM`, `QB_PRODUCTNUM`) satisfies MSI `LaunchConditions` without triggering interactive UI prompts.
3. **Zero-Trust Connectivity:** Instead of opening port `3389` to `0.0.0.0/0`, RDP sessions are tunneled locally (`localhost:13389`) over SSH port forwarding through the public bastion or via AWS SSM Port Forwarding.

---

## Getting Started

### Prerequisites
* [Terraform](https://hashicorp.com) `>= 1.5.0`
* [AWS CLI](https://amazon.com) configured with appropriate IAM permissions
* An EC2 Key Pair (`.pem`) and a private S3 bucket containing the QuickBooks installer

### Deployment Steps
```bash
# 1. Initialize Terraform providers
terraform init

# 2. Validate configuration syntax
terraform validate

# 3. Review execution plan
terraform plan

# 4. Provision infrastructure
terraform apply
```

### Connecting to the Private Windows Server
Open an encrypted SSH tunnel through the bastion gateway:
```bash
ssh -i "accounting-lab-key.pem" -L 13389:<WINDOWS_PRIVATE_IP>:3389 ec2-user@<GATEWAY_PUBLIC_IP> -N
```
Then connect via Remote Desktop (`mstsc`) to `localhost:13389`.

### Cleanup
To avoid ongoing AWS charges when lab testing is paused or finished:
```bash
# Stop instances to preserve EBS state without compute charges
aws ec2 stop-instances --instance-ids <WINDOWS_INSTANCE_ID> <GATEWAY_INSTANCE_ID>

# Or destroy all provisioned resources
terraform destroy
```

---

## Author
**Jose Renato De Souza**  
Cloud Architecture | DevOps | Network Security  
[GitHub Profile](https://github.com)
'@ | Set-Content -Path "README.md" -Encoding UTF8

### Architectural Decision: Decoupled Infrastructure & Application Provisioning
* **Phase 1 — Infrastructure Provisioning (`terraform apply`):** Deploys networking, IAM roles, EC2 instances, and registers the custom SSM Document without blocking Terraform execution on heavy desktop installers.
* **Phase 2 — Application Configuration (AWS SSM / GitHub Actions):** Triggers the QuickBooks Enterprise installation independently after instance health checks pass, preventing `terraform.tfstate` tainting and simplifying troubleshooting or Golden AMI creation.
