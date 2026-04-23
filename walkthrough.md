# 📋 Phân Tích Dự Án IaC (Infrastructure as Code)

## 1. Cấu Trúc Thư Mục Dự Án

```
iac/
├── .gitignore                    # Ignore terraform lock, cache
├── .gitlab-ci.yml                # CI/CD pipeline chính (IaC scanning)
│
├── modules/                      # 🧩 Terraform Modules (tái sử dụng)
│   └── vpc-eks/                  # Module chính: VPC + EKS + Add-ons
│       ├── 1_vpc.tf              # Tạo VPC (subnets, NAT Gateway, Flow Logs)
│       ├── 2_eks_cluster.tf      # Tạo EKS Cluster + Managed Node Group
│       ├── 3_addons.tf           # EKS Add-ons (VPC CNI, CoreDNS, kube-proxy, Pod Identity)
│       ├── 4_alb_ingress_controller.tf  # ALB Ingress Controller (IAM + Helm)
│       ├── 5_karpenter.tf        # Karpenter Autoscaler (NodePool + EC2NodeClass)
│       ├── 6_ebs_csi_driver.tf   # EBS CSI Driver + GP3 StorageClass
│       ├── 7_metrics_server.tf   # Metrics Server (cho HPA/VPA)
│       ├── 8_secret-csi.tf       # Secrets Store CSI Driver + AWS Provider
│       ├── sub_provider.tf       # Provider configs (Helm, kubectl, AWS Virginia)
│       ├── variable.tf           # Biến đầu vào module
│       └── .gitlab-ci.yml        # CI scan cho module này
│
├── terragrunt/                   # 🔧 Terragrunt Wrapper
│   ├── root.hcl                  # Config gốc (S3 backend, providers, versions)
│   └── dev/                      # Environment: Development
│       └── vpc-eks/
│           ├── terragrunt.hcl    # Config cho dev VPC-EKS
│           └── output.txt        # Output log
│
├── ecr/                          # 📦 ECR - Container Registry
│   ├── main.tf                   # 10 repositories + Lifecycle Policies (6 rules)
│   ├── variables.tf              # Danh sách repo names (Online Boutique services)
│   ├── output.tf                 # URLs, login command
│   └── .gitlab-ci.yml            # CI scan
│
├── iam/                          # 🔐 IAM Roles & Policies
│   ├── ecr-get-image/            # Role cho ArgoCD pull ECR images
│   │   ├── main.tf
│   │   ├── trust-policy.json     # Trust: ServiceAccount argocd:*
│   │   ├── role-policy.json      # Quyền: ECR pull
│   │   └── output.tf
│   ├── falco/                    # Role cho Falco đọc CloudWatch Logs
│   │   ├── main.tf
│   │   ├── trust-policy.json     # Trust: ServiceAccount falco:falcosecurity
│   │   ├── role-policy.json      # Quyền: CloudWatch Logs read
│   │   ├── output.tf
│   │   └── .gitlab-ci.yml
│   └── online-boutique/          # Role cho Online Boutique đọc Secrets Manager
│       ├── main.tf
│       ├── trust-policy.json     # Trust: ServiceAccount online-boutique:*
│       ├── role-policy.json      # Quyền: SecretsManager read
│       ├── note.txt              # Ghi chú cần đổi ARN
│       ├── output.tf
│       └── .gitlab-ci.yml
│
├── lambda/                       # ⚡ Lambda Function
│   ├── main.tf                   # Lambda + IAM Role (Bedrock Full Access)
│   ├── main.py                   # Python code: DefectDojo → Bedrock AI → Risk Assessment
│   ├── lambda_function.zip       # Packaged function
│   └── .gitlab-ci.yml            # CI scan
│
├── cloudflare/                   # 🌐 Cloudflare DNS
│   ├── main.tf                   # Tạo A records + CNAME records
│   ├── variables.tf              # API token, Zone ID, records config
│   └── .gitlab-ci.yml            # CI scan
│
└── secret-manager/               # 🗝️ AWS Secrets Manager
    ├── main.tf                   # Secret: dev-online-boutique
    └── .gitlab-ci.yml            # CI scan
```

---

## 2. Giải Thích Chi Tiết Từng Thành Phần

### 🧩 `modules/vpc-eks/` — Module Hạ Tầng Chính

Đây là **trái tim** của dự án, tạo ra toàn bộ hạ tầng Kubernetes trên AWS:

| File | Mục đích | Chi tiết |
|------|---------|---------|
| `1_vpc.tf` | Tạo VPC | CIDR `10.1.0.0/16`, 2 AZ (1a, 1b), public/private subnets, NAT Gateway, VPC Flow Logs |
| `2_eks_cluster.tf` | Tạo EKS Cluster | Version 1.33, 1 managed node group `m7i-flex.large` (addon nodes với taint `CriticalAddonsOnly`) |
| `3_addons.tf` | EKS Add-ons | VPC CNI, CoreDNS, kube-proxy, Pod Identity Agent |
| `4_alb_ingress_controller.tf` | ALB Controller | IAM Role (IRSA) + Helm chart, cho phép tạo ALB từ Kubernetes Ingress |
| `5_karpenter.tf` | Autoscaler | Karpenter v1.6.0, NodePool spot+on-demand (`m7i-flex.large`), tự động scale workload nodes |
| `6_ebs_csi_driver.tf` | Storage | EBS CSI Driver + StorageClass `gp3-waitforfirstcustomer` (mặc định, encrypted) |
| `7_metrics_server.tf` | Monitoring | Metrics Server cho HPA/VPA hoạt động |
| `8_secret-csi.tf` | Secret Management trên K8s | Secrets Store CSI Driver + AWS Provider + IAM Role + Secret trong Secrets Manager |

### 🔧 `terragrunt/` — Quản Lý Environments

- **`root.hcl`**: Config chung — S3 backend bucket, AWS provider, required providers (AWS, kubectl, Helm, Kubernetes)
- **`dev/vpc-eks/terragrunt.hcl`**: Override biến cho môi trường **dev** (project=`thesis`, environment=`dev`)

> [!IMPORTANT]
> Terragrunt giúp tái sử dụng module `vpc-eks` cho nhiều environment (dev, staging, prod) mà chỉ cần thay đổi biến.

### 📦 `ecr/` — Container Registry

- Tạo **10 ECR repositories** cho các microservices của [Google Online Boutique](https://github.com/GoogleCloudPlatform/microservices-demo): adservice, cartservice, checkoutservice, currencyservice, emailservice, frontend, paymentservice, productcatalogservice, recommendationservice, shippingservice
- **6 Lifecycle rules**: Giữ 10 images cho mỗi prefix (prod-, uat-, staging-, dev-), 30 cho release-, 50 cho tất cả tags khác

### 🔐 `iam/` — IAM Roles (IRSA - IAM Roles for Service Accounts)

| Sub-folder | Service Account | Namespace | Quyền |
|-----------|----------------|-----------|-------|
| `ecr-get-image` | `argocd:*` | argocd | ECR Pull images |
| `falco` | `falco:falcosecurity` | falco | CloudWatch Logs Read |
| `online-boutique` | `online-boutique:*` | online-boutique | Secrets Manager Read |

> Tất cả sử dụng **OIDC Federation** (IRSA) để Kubernetes Service Accounts assume AWS IAM Roles.

### ⚡ `lambda/` — AI Security Assessment

- **Lambda Function**: `bedrock-ai-suggestion` (Python 3.14, 1GB RAM, 15min timeout)
- **Chức năng**: Lấy findings từ **DefectDojo** → Enrichment với CWE threat intelligence → Đánh giá rủi ro bằng **Amazon Bedrock** (Claude Sonnet 4) theo chuẩn **OWASP ASVS** → Cập nhật lại DefectDojo
- **Layer**: AWSSDKPandas-Python314

### 🌐 `cloudflare/` — DNS Management

- Quản lý **A records** và **CNAME records** trên Cloudflare
- Cần Cloudflare API Token và Zone ID (truyền qua `terraform.tfvars` — đã gitignore)

### 🗝️ `secret-manager/` — AWS Secrets Manager

- Tạo secret `dev-online-boutique` cho namespace `online-boutique` trên EKS

---

## 3. Sơ Đồ Kiến Trúc Hệ Thống

```mermaid
graph TB
    subgraph "CI/CD Pipeline"
        GL["GitLab CI"]
        CS["IaC Scanning<br/>(Checkov + Snyk + Terrascan)"]
        GL --> CS
    end

    subgraph "Terragrunt Layer"
        TG_ROOT["root.hcl<br/>(S3 Backend + Providers)"]
        TG_DEV["dev/vpc-eks<br/>(Environment Config)"]
        TG_ROOT --> TG_DEV
    end

    subgraph "AWS Infrastructure"
        subgraph "Networking"
            VPC["VPC 10.1.0.0/16"]
            PUB["Public Subnets<br/>(10.1.4.0/24, 10.1.5.0/24)"]
            PRI["Private Subnets<br/>(10.1.1.0/24, 10.1.2.0/24)"]
            NAT["NAT Gateway"]
            VPC --> PUB
            VPC --> PRI
            PUB --> NAT
            NAT --> PRI
        end

        subgraph "EKS Cluster (thesis-dev)"
            EKS["EKS Control Plane<br/>v1.33"]
            ADDON_NG["Addon Node Group<br/>(m7i-flex.large, taint)"]
            KARP_NG["Karpenter Nodes<br/>(spot + on-demand)"]

            subgraph "Add-ons"
                CNI["VPC CNI"]
                CDNS["CoreDNS"]
                KP["kube-proxy"]
                PI["Pod Identity"]
                ALB["ALB Controller"]
                KARP["Karpenter v1.6"]
                EBS["EBS CSI Driver"]
                MS["Metrics Server"]
                SCSI["Secrets Store<br/>CSI Driver"]
            end

            EKS --> ADDON_NG
            EKS --> KARP_NG
        end

        subgraph "Container Registry"
            ECR["ECR<br/>(10 repos: adservice,<br/>cartservice, frontend...)"]
        end

        subgraph "Security & Secrets"
            SM["Secrets Manager<br/>(dev-online-boutique)"]
            IAM_ECR["IAM: ecr-pull-role<br/>(ArgoCD → ECR)"]
            IAM_FALCO["IAM: falco-cloudwatch<br/>(Falco → CloudWatch)"]
            IAM_OB["IAM: online-boutique-secret<br/>(App → Secrets Manager)"]
        end

        subgraph "Serverless"
            LAMBDA["Lambda: bedrock-ai-suggestion<br/>(Python 3.14)"]
            BEDROCK["Amazon Bedrock<br/>(Claude Sonnet 4)"]
            LAMBDA --> BEDROCK
        end
    end

    subgraph "External Services"
        CF["Cloudflare DNS<br/>(A + CNAME Records)"]
        DD["DefectDojo<br/>(Security Findings)"]
        CWE["CIRCL CWE API<br/>(Threat Intelligence)"]
    end

    TG_DEV --> VPC
    TG_DEV --> EKS
    LAMBDA --> DD
    LAMBDA --> CWE
    IAM_ECR -. "IRSA" .-> ECR
    IAM_OB -. "IRSA" .-> SM
    SCSI -. "mount secrets" .-> SM
    CF -. "DNS → ALB" .-> ALB

    style EKS fill:#ff9900,color:#000
    style VPC fill:#8c4fff,color:#fff
    style ECR fill:#2196F3,color:#fff
    style LAMBDA fill:#FF9800,color:#000
    style CF fill:#f48120,color:#fff
    style SM fill:#dd3522,color:#fff
    style BEDROCK fill:#2e7d32,color:#fff
```

### Sơ Đồ Luồng CI/CD IaC Scanning

```mermaid
flowchart LR
    A["Developer Push Code"] --> B{"GitLab CI<br/>(MR hoặc main)"}
    B --> C["Checkov Scan"]
    B --> D["Snyk IaC Scan"]
    B --> E["Terrascan Scan"]

    C --> F{"Pass?"}
    D --> F
    E --> F

    F -->|"✅ Pass"| G["Merge / Deploy"]
    F -->|"❌ Fail"| H["Fix & Re-push"]

    style C fill:#4CAF50,color:#fff
    style D fill:#9C27B0,color:#fff
    style E fill:#FF5722,color:#fff
```

---

## 4. Hướng Dẫn Chạy Dự Án

### 4.1. Yêu Cầu Cài Đặt

> [!IMPORTANT]
> Bạn cần cài đặt **cả Terraform lẫn Terragrunt** vì module VPC-EKS chính được quản lý qua Terragrunt.
> Các thành phần khác (ECR, IAM, Lambda, Cloudflare, Secret Manager) chạy trực tiếp bằng Terraform.

| Tool | Mục đích | Link tải |
|------|---------|---------|
| **Terraform** ≥ 1.0 | IaC engine | [terraform.io/downloads](https://developer.hashicorp.com/terraform/downloads) |
| **Terragrunt** | Wrapper quản lý environments | [terragrunt.io](https://terragrunt.gruntwork.io/docs/getting-started/install/) |
| **AWS CLI** v2 | Authenticate với AWS | [aws.amazon.com/cli](https://aws.amazon.com/cli/) |

### 4.2. Cấu Hình AWS Credentials

```powershell
# Cấu hình AWS CLI (chạy 1 lần)
aws configure
# AWS Access Key ID: <YOUR_ACCESS_KEY>
# AWS Secret Access Key: <YOUR_SECRET_KEY>
# Default region name: ap-southeast-1
# Default output format: json

# Kiểm tra đã kết nối thành công
aws sts get-caller-identity
```

### 4.3. ⚠️ Các Biến Cần Thay Đổi Trước Khi Chạy

> [!CAUTION]
> **BẮT BUỘC phải đổi** các giá trị sau trước khi chạy, nếu không sẽ lỗi.

#### a) S3 Bucket Name (Lưu Terraform State)

Bạn cần tạo S3 bucket **trước** rồi đổi tên bucket trong các file sau:

```powershell
# Tạo S3 bucket (chạy 1 lần, tên bucket phải unique toàn cầu)
aws s3 mb s3://YOUR-UNIQUE-BUCKET-NAME --region ap-southeast-1
```

| File | Dòng cần đổi |
|------|-------------|
| [root.hcl](file:///c:/Users/admin/Desktop/IaC/iac/terragrunt/root.hcl#L3) | `bucket = "terraform-state-01032026"` → `bucket = "YOUR-UNIQUE-BUCKET-NAME"` |
| [ecr/main.tf](file:///c:/Users/admin/Desktop/IaC/iac/ecr/main.tf#L10) | `bucket = "terraform-state-01032026"` |
| [lambda/main.tf](file:///c:/Users/admin/Desktop/IaC/iac/lambda/main.tf#L16) | `bucket = "terraform-state-01032026"` |
| [cloudflare/main.tf](file:///c:/Users/admin/Desktop/IaC/iac/cloudflare/main.tf#L11) | `bucket = "terraform-state-01032026"` |
| [secret-manager/main.tf](file:///c:/Users/admin/Desktop/IaC/iac/secret-manager/main.tf#L10) | `bucket = "terraform-state-01032026"` |
| [iam/falco/main.tf](file:///c:/Users/admin/Desktop/IaC/iac/iam/falco/main.tf#L11) | `bucket = "terraform-state-01032026"` |
| [iam/online-boutique/main.tf](file:///c:/Users/admin/Desktop/IaC/iac/iam/online-boutique/main.tf#L10) | `bucket = "terraform-state-01032026"` |
| [iam/ecr-get-image/main.tf](file:///c:/Users/admin/Desktop/IaC/iac/iam/ecr-get-image/main.tf#L10) | `bucket = "terraform-state-01032026"` |

#### b) AWS Account ID

Account ID hiện tại hardcode là `368428768110`. Cần đổi trong các file JSON:

```powershell
# Lấy Account ID của bạn
aws sts get-caller-identity --query Account --output text
```

| File | Giá trị cần đổi |
|------|----------------|
| [iam/falco/trust-policy.json](file:///c:/Users/admin/Desktop/IaC/iac/iam/falco/trust-policy.json#L7) | `368428768110` → `YOUR_ACCOUNT_ID` |
| [iam/falco/role-policy.json](file:///c:/Users/admin/Desktop/IaC/iac/iam/falco/role-policy.json#L14) | `043902793725` → `YOUR_ACCOUNT_ID` |
| [iam/online-boutique/trust-policy.json](file:///c:/Users/admin/Desktop/IaC/iac/iam/online-boutique/trust-policy.json#L7) | `368428768110` → `YOUR_ACCOUNT_ID` |
| [iam/online-boutique/role-policy.json](file:///c:/Users/admin/Desktop/IaC/iac/iam/online-boutique/role-policy.json#L10) | `368428768110` → `YOUR_ACCOUNT_ID` (**cả secret ARN**) |
| [iam/ecr-get-image/trust-policy.json](file:///c:/Users/admin/Desktop/IaC/iac/iam/ecr-get-image/trust-policy.json#L7) | `368428768110` → `YOUR_ACCOUNT_ID` |

#### c) EKS OIDC Provider ID

Trong các trust-policy.json, OIDC Provider ID (`50BC08C9BBE30443A57A429D3F33422A`) sẽ **chỉ có sau khi tạo EKS cluster**. Nên IAM roles này phải deploy **sau** khi EKS đã chạy.

#### d) Karpenter AMI ID

Trong [5_karpenter.tf](file:///c:/Users/admin/Desktop/IaC/iac/modules/vpc-eks/5_karpenter.tf#L92), AMI ID `ami-0ebf74f8ba7318d44` là dành cho `ap-southeast-1`. Nếu đổi region thì cần đổi AMI.

#### e) Cloudflare Credentials

Tạo file `cloudflare/terraform.tfvars` (đã gitignore):

```hcl
cloudflare_api_token = "YOUR_CLOUDFLARE_API_TOKEN"
cloudflare_zone_id   = "YOUR_ZONE_ID"

a_records = [
  {
    name    = "app"
    content = "1.2.3.4"  # IP của ALB
    proxied = true
  }
]

cname_records = []
```

---

### 4.4. 🚀 Thứ Tự Triển Khai (Rất Quan Trọng!)

> [!WARNING]
> Phải deploy theo đúng thứ tự vì có dependency giữa các thành phần.

```
Bước 1: ECR           ← Tạo container registry trước
Bước 2: VPC + EKS     ← Hạ tầng chính (dùng Terragrunt)
Bước 3: Secret Manager ← Tạo secrets
Bước 4: IAM Roles      ← Cần OIDC Provider ID từ bước 2
Bước 5: Lambda         ← Độc lập, deploy lúc nào cũng được
Bước 6: Cloudflare     ← Cần ALB IP/DNS từ bước 2
```

### 4.5. Chạy Từng Bước

#### **Bước 1: Deploy ECR**

```powershell
cd c:\Users\admin\Desktop\IaC\iac\ecr

# Khởi tạo Terraform (tải providers, config backend)
terraform init

# Xem trước những gì sẽ tạo
terraform plan

# Triển khai (nhập "yes" khi được hỏi)
terraform apply
```

#### **Bước 2: Deploy VPC + EKS (dùng Terragrunt)**

```powershell
cd c:\Users\admin\Desktop\IaC\iac\terragrunt\dev\vpc-eks

# Khởi tạo (Terragrunt sẽ tự gọi terraform init)
terragrunt init

# Xem trước
terragrunt plan

# Triển khai (mất 15-25 phút)
terragrunt apply
```

> [!NOTE]
> Sau khi EKS tạo xong, lấy OIDC Provider ID:
> ```powershell
> aws eks describe-cluster --name thesis-dev --query "cluster.identity.oidc.issuer" --output text
> # Output: https://oidc.eks.ap-southeast-1.amazonaws.com/id/XXXXXXXXXXXXXXXX
> # Lấy phần sau /id/ → đó là OIDC Provider ID
> ```
> Cập nhật OIDC ID vào các file `trust-policy.json` ở thư mục `iam/`.

#### **Bước 3: Deploy Secret Manager**

```powershell
cd c:\Users\admin\Desktop\IaC\iac\secret-manager
terraform init
terraform plan
terraform apply
```

#### **Bước 4: Deploy IAM Roles** (sau khi có OIDC ID)

```powershell
# ECR Pull Role (cho ArgoCD)
cd c:\Users\admin\Desktop\IaC\iac\iam\ecr-get-image
terraform init
terraform apply

# Falco Role
cd c:\Users\admin\Desktop\IaC\iac\iam\falco
terraform init
terraform apply

# Online Boutique Role
cd c:\Users\admin\Desktop\IaC\iac\iam\online-boutique
terraform init
terraform apply
```

#### **Bước 5: Deploy Lambda**

```powershell
cd c:\Users\admin\Desktop\IaC\iac\lambda
terraform init
terraform apply
```

#### **Bước 6: Deploy Cloudflare DNS** (tuỳ chọn)

```powershell
cd c:\Users\admin\Desktop\IaC\iac\cloudflare

# Tạo file terraform.tfvars trước (xem mục 4.3e)
terraform init
terraform apply
```

---

### 4.6. Các Lệnh Terraform Hay Dùng

```powershell
# Xem trạng thái resources đã tạo
terraform state list

# Xem chi tiết 1 resource
terraform state show <resource_name>

# Xem output values
terraform output

# Hủy toàn bộ resources (CẨN THẬN!)
terraform destroy

# Format code
terraform fmt

# Validate syntax
terraform validate
```

### 4.7. Các Lệnh Terragrunt Tương Đương

```powershell
terragrunt init        # = terraform init  (với auto S3 backend)
terragrunt plan        # = terraform plan
terragrunt apply       # = terraform apply
terragrunt destroy     # = terraform destroy
terragrunt output      # = terraform output
```

---

## 5. Tổng Kết Nhanh

| Câu hỏi | Trả lời |
|---------|---------|
| Cần Terragrunt không? | **Có**, cho module VPC-EKS. Các module khác chạy Terraform trực tiếp |
| Đổi gì trước khi chạy? | **S3 bucket name** + **AWS Account ID** (tối thiểu) |
| Deploy gì đầu tiên? | **ECR** → **VPC+EKS** → **Secret Manager** → **IAM** → **Lambda** → **Cloudflare** |
| Mất bao lâu? | VPC+EKS: ~20 phút, còn lại: ~1-2 phút mỗi cái |
| Region? | `ap-southeast-1` (Singapore) |
