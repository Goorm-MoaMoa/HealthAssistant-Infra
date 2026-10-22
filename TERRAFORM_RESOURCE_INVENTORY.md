# HealthAssistant 3차 프로젝트: AWS 자원 목록 및 Terraform 관리 경계 정의서

> **작성일**: 2026.10.13  
> **담당자**: 정영석 (인프라·복구), 송재현 (배포·운영)  
> **대상 계정 / 리전**: `522448739569` / `ap-northeast-2` (서울)  
> **목적**: 3차 서비스가 의존하는 전체 AWS 자원을 목록화하고, Terraform 관리 방식(**신규 생성 / Import 편입 / 외부 참조 / 관리 제외**)과 소유권 경계를 명확히 정의함.

---

## 1. 관리 방식 분류 기준 (Management Policy)

| 분류 | 테라폼 문법 | 적용 기준 및 원칙 |
| :--- | :---: | :--- |
| **1. Import 편입** | `resource` + `import` | 2차 프로젝트부터 운영 중인 핵심 인프라(VPC, 서브넷, RDS, ECR, SQS 등)로, 중단 없이 Terraform 상태(`tfstate`)로 인수하여 코드로 형상 관리할 자원 |
| **2. 신규 생성 (Create)** | `resource` | 3차 프로젝트 목표(EKS 전환, 최소 권한 IRSA, 원격 State 관리, Velero 백업) 달성을 위해 Terraform으로 새로 프로비저닝할 자원 |
| **3. 외부 참조 (Data)** | `data` | 재생성 시 데이터/인증 유실 위험이 크거나 기존 배포 경로를 그대로 유지하기로 합의된 자원 (읽기 전용으로 ID/ARN만 참조) |
| **4. 관리 제외 (Exclude)** | 미작성 (외부 위임/폐기) | **Kubernetes 컨트롤러(ALB Controller)**에 소유권을 위임한 자원, 기존 CloudFormation 관리 자원(중복 관리 금지), 또는 EKS 전환 후 폐기할 구(ECS/EC2) 자원 |

---

## 2. 전체 AWS 자원 목록 및 Terraform 관리 경계표

### 2-1. 네트워크 및 보안 (Network & Security)

| 구분 | 리소스 종류 | 리소스 식별자 (ID / 이름) | 관리 구분 | 현재 상태 | 관리 경계 / 설계 사유 및 검증 방안 |
| :--- | :--- | :--- | :---: | :---: | :--- |
| 네트워크 | **VPC** | `vpc-0ab5a605a25fbdc83`<br/>(`172.31.0.0/16`) | **Import 편입** | ✅ **완료** (`network.tf`) | 기존 RDS와 EKS 간 내부 통신을 유지하기 위해 기본 VPC 편입 완료 (`0 destroyed` 검증 완료) |
| 네트워크 | **VPC 보조 CIDR** | `vpc-cidr-assoc-0bd55ec79ebf98bf9`<br/>(`172.32.0.0/16`) | **Import 편입** | ✅ **완료** (`network.tf`) | 프라이빗/퍼블릭 서브넷이 속한 확장 대역 편입 완료 |
| 네트워크 | **Internet Gateway** | `igw-0e66bb91fa9d996ba`<br/>(`goorm-test`) | **Import 편입** | ✅ **완료** (`network.tf`) | 외부 인터넷 통신 게이트웨이 편입 완료 |
| 네트워크 | **Public Subnets (3개)** | • `subnet-0cada00e5c0c11e0d` (2a)<br/>• `subnet-0f45ea726a2db878e` (2b)<br/>• `subnet-0d04d1adcadd91d3b` (2c) | **Import 편입** | ✅ **완료** (`network.tf`) | **추후 변경 계획**: AWS Load Balancer Controller가 ALB를 자동 배치할 수 있도록 `kubernetes.io/role/elb = 1` 태그 추가 예정 |
| 네트워크 | **Private Subnets (2개)** | • `subnet-0450368efc06875de` (2a)<br/>• `subnet-01e4855e69c40667b` (2c) | **Import 편입** | ✅ **완료** (`network.tf`) | RDS가 위치한 격리 서브넷 편입 완료. 내부 ELB 필요 시 `kubernetes.io/role/internal-elb = 1` 태그 추가 |
| 네트워크 | **Route Table** | `rtb-090d051c4d89f2807` | **Import 편입** | ⏳ 작성 예정 | VPC 메인 라우팅 테이블 (`0.0.0.0/0 -> IGW`) 편입 예정 |
| 보안그룹 | **RDS 보안 그룹** | `sg-0d922d5094c7658cb`<br/>(`RDS-PostgreSQL`) | **Import 편입** | ⏳ 작성 예정 (`security.tf`) | 기존 백엔드 외에 **신규 EKS 노드/파드 대역에서의 5432 포트 접근 허용 규칙**을 코드로 추가 관리 |
| 보안그룹 | **EKS 클러스터/노드 SG** | `healthassistant-eks-sg` (신규) | **신규 생성** | ⏳ 작성 예정 (`security.tf`) | EKS Control Plane ↔ Worker Node 및 ALB ↔ Pod 간 최소 권한 통신 허용 |

---

### 2-2. 컴퓨팅 및 컨테이너 (Compute & Kubernetes)

| 구분 | 리소스 종류 | 리소스 식별자 (ID / 이름) | 관리 구분 | 현재 상태 | 관리 경계 / 설계 사유 및 검증 방안 |
| :--- | :--- | :--- | :---: | :---: | :--- |
| K8s | **EKS Cluster** | `healthassistant-eks` (신규) | **신규 생성** | ⏳ 작성 예정 (`eks.tf`) | 3차 프로젝트 단일 실행 환경. 백엔드·분석 워커·모니터링·Argo CD·Velero 구동 |
| K8s | **EKS Node Group** | `healthassistant-node-group` (신규) | **신규 생성** | ⏳ 작성 예정 (`eks.tf`) | 백엔드 HPA(1~2 Pod) 시험 및 운영 파드 구동을 위한 자원 여유 확보 (노드 자동 확장은 범위 제외) |
| 이미지 | **ECR Repository (2개)** | • `healthassistant-backend`<br/>• `healthassistant-analysis` | **Import 편입** | ⏳ 작성 예정 (`ecr.tf`) | 기존 도커 이미지 저장소 유지. GitHub Actions CI에서 커밋 태그/Digest 기반으로 이미지 Push |
| 레거시 | **기존 ECS 클러스터/서비스** | `healthassistant-cluster`<br/>(`backend-service`, `worker-service`) | **관리 제외** | 전환 후 정리 | EKS 배포 검증 완료 전까지 비교/롤백용 참고 후, EKS 전환 시 태스크 0으로 중지 (중복 실행 방지) |
| 레거시 | **중지된 EC2 (2대)** | • `i-05b67c553509ea109` (Backend)<br/>• `i-0fde482d31c01bce2` (Analysis) | **관리 제외** | 중지 상태 | 1·2차 초기 테스트용 인스턴스로 3차 아키텍처에서 사용하지 않음 (불필요한 EBS 비용 절감을 위해 정리 검토) |

---

### 2-3. 권한 및 보안 (IAM & IRSA — 최소 권한 분리)

| 구분 | 리소스 종류 | 리소스 식별자 (ID / 이름) | 관리 구분 | 현재 상태 | 관리 경계 / 설계 사유 및 검증 방안 |
| :--- | :--- | :--- | :---: | :---: | :--- |
| 인증 | **EKS OIDC Provider** | `aws_iam_openid_connect_provider` | **신규 생성** | ⏳ 작성 예정 (`iam.tf`) | 쿠버네티스 ServiceAccount에 개별 AWS IAM Role을 부여(IRSA)하기 위한 인증 기반 |
| 권한 | **클러스터 / 노드 IAM Role** | `eks-cluster-role`, `eks-node-role` | **신규 생성** | ⏳ 작성 예정 (`iam.tf`) | EKS 제어판 및 워커 노드 기본 동작 권한 (`AmazonEKSWorkerNodePolicy`, `AmazonEC2ContainerRegistryReadOnly` 등) |
| 권한 | **백엔드 SA IAM Role** | `healthassistant-backend-irsa` | **신규 생성** | ⏳ 작성 예정 (`iam.tf`) | 백엔드 파드 전용 최소 권한 (SQS 메시지 발신, S3 업로드/조회 등) |
| 권한 | **분석 워커 SA IAM Role** | `healthassistant-worker-irsa` | **신규 생성** | ⏳ 작성 예정 (`iam.tf`) | 분석 워커 파드 전용 최소 권한 (SQS 큐 메시지 수신·삭제) |
| 권한 | **ALB Controller IAM Role** | `aws-load-balancer-controller-irsa` | **신규 생성** | ⏳ 작성 예정 (`iam.tf`) | K8s Ingress 생성 시 AWS ALB 및 Target Group을 자동 프로비저닝할 수 있는 권한 |
| 권한 | **Velero 백업 IAM Role** | `velero-backup-irsa` | **신규 생성** | ⏳ 작성 예정 (`iam.tf`) | K8s 리소스 백업 S3 버킷 읽기/쓰기 및 볼륨 스냅샷 생성/복원 권한 |

---

### 2-4. 데이터베이스 · 메시지 큐 · 백업 (Data, Messaging & DR)

| 구분 | 리소스 종류 | 리소스 식별자 (ID / 이름) | 관리 구분 | 현재 상태 | 관리 경계 / 설계 사유 및 검증 방안 |
| :--- | :--- | :--- | :---: | :---: | :--- |
| DB | **RDS PostgreSQL** | `goormdb-private`<br/>(`db.t3.micro`, 20GB) | **Import 편입** | ⏳ 작성 예정 (`database.tf`) | 기존 운영 DB 편입. 7일 자동 백업 유지 및 `prevent_destroy = true` 설정으로 삭제 사고 방지 |
| DB | **RDS 서브넷 그룹** | `rds-private-subnet-group` | **Import 편입** | ⏳ 작성 예정 (`database.tf`) | Private Subnet A/C가 묶인 DB 서브넷 그룹 편입 |
| DB복구 | **RDS 격리 복원 인스턴스** | `goormdb-restore-test` (시험 시 생성) | **신규 생성 (시험용)** | ⏳ 스크립트화 | 복원 실증 시험 시 스냅샷 기반으로 별도 DB 생성 → Available 대기 → 연결 확인 후 삭제 |
| 큐 | **SQS Queue & DLQ** | 분석 요청 큐 및 Dead Letter Queue | **Import 편입** | ⏳ 작성 예정 (`sqs.tf`) | 백엔드 → Worker 비동기 분석 파이프라인. 지연(5분) 및 DLQ(1건 이상) 경보와 연동. (복원 시험 시에는 별도 테스트 큐로 분리) |
| 백업 | **Velero 백업 S3 버킷** | `healthassistant-velero-backup-522448739569` | **신규 생성** | ⏳ 작성 예정 (`backup.tf`) | K8s 대상 네임스페이스 일일 예약 백업 및 7일 보존용 전용 버킷 (암호화 및 퍼블릭 차단 적용) |
| 상태 | **Terraform State S3 & DynamoDB** | • `healthassistant-tfstate-522448739569`<br/>• `healthassistant-tfstate-lock` | **신규 생성** | ⏳ 작성 예정 (`backend.tf`) | 2인 협업 시 상태 파일 암호화·버전 관리·접근 제한 및 동시 실행 충돌(Lock) 방지 |

---

### 2-5. 진입점(ALB) · 프론트엔드 · 외부 서비스 (Frontend, DNS & Auth)

| 구분 | 리소스 종류 | 리소스 식별자 (ID / 이름) | 관리 구분 | 현재 상태 | 관리 경계 / 설계 사유 및 검증 방안 |
| :--- | :--- | :--- | :---: | :---: | :--- |
| 진입점 | **EKS Ingress용 ALB** | K8s Ingress가 동적 생성 | **관리 제외 (컨트롤러 위임)** | K8s 위임 | **소유권 분리**: Terraform이 직접 만들지 않고, K8s `Ingress` 매니페스트를 통해 **AWS Load Balancer Controller**가 생명주기를 전담 관리 |
| 진입점 | **기존 ECS용 ALB** | `alb-healthassistant` | **관리 제외** | 전환 후 정리 | 기존 ECS 전용 로드밸런서. EKS Ingress ALB 개통 및 DNS 전환 완료 후 정리 |
| DNS | **Route53 호스팅 영역** | `healthassistant.cloud`<br/>(`Z09409391JBVHIE8LTELQ`) | **외부 참조 (`data`)** | ⏳ 작성 예정 | 최상위 도메인 영역은 삭제 방지를 위해 `data "aws_route53_zone"`으로 참조만 수행 |
| 웹/CDN | **관리자 웹 S3 & CloudFront** | • `healthassistant-admin-web`<br/>• `E2ZOH1DMBPO0KX` (`d1kiij9o8chyr4...`) | **외부 참조 / 현행 유지** | 현행 유지 | 계획서 원칙(*"관리자 웹 배포는 기존 경로를 유지한다"*)에 따라 기존 구성을 보존하고 변경 대상에서 제외 |
| 인증 | **Amazon Cognito** | 기존 User Pool | **외부 참조 (`data`)** | 현행 유지 | 가입 회원 정보 보호를 위해 재생성하지 않으며, 백엔드 파드에 환경변수/Secret으로 Pool ID 주입 |
| CI/CD | **기존 CodePipeline 버킷 / CFn** | • `codepipeline-ap-northeast-2-...`<br/>• `codepipelinestartertempla-...` | **관리 제외** | 중복 방지 | **중복 관리 금지 원칙**: 기존 CloudFormation 및 CodePipeline 자원은 Terraform에 편입하지 않으며, GitHub Actions + Argo CD 전환 시 비활성화 |

---

## 3. 도구 간 자원 소유권 경계 (Ownership Boundary)

기획 평가 및 발표에서 가장 자주 질문받는 **"누가 어떤 자원을 소유하고 관리하는가?"**에 대한 명확한 기준입니다:

```mermaid
flowchart TB
    subgraph TF ["1. Terraform 소유 영역 (정영석 주담당)"]
        VPC["VPC / 서브넷 / IGW / 라우팅"]
        SG["보안 그룹 (RDS SG, EKS SG)"]
        IAM["IAM Roles & OIDC (IRSA 최소권한)"]
        EKS["EKS Control Plane & Node Group"]
        Data["RDS(원본) / SQS / ECR / S3(백업·State)"]
    end

    subgraph Ansible ["2. Ansible 소유 영역 (송재현 주담당)"]
        Tools["관리 서버 도구 (kubectl, Helm, AWS CLI)"]
        Init["Argo CD / LBC / Velero / Prometheus 초기 설치"]
    end

    subgraph GitOps ["3. GitOps & K8s Controller 소유 영역 (송재현·공동)"]
        Argo["Argo CD: 백엔드·워커 Deployment, Service, HPA"]
        LBC["AWS LB Controller: Ingress 기반 ALB & Target Group 자동 생성"]
    end

    TF -->|"클러스터 및 IRSA 권한 제공"| Ansible
    Ansible -->|"컨트롤러 및 GitOps 엔진 부트스트랩"| GitOps
```

1. **Terraform과 CloudFormation의 경계**:
   * 기존 CloudFormation으로 생성된 CodePipeline 관련 자원은 Terraform으로 가져오지(Import) 않아 양쪽 도구가 같은 자원을 두고 충돌하는 현상을 원천 차단합니다.
2. **Terraform과 AWS Load Balancer Controller의 경계**:
   * **Terraform**은 서브넷 태그(`kubernetes.io/role/elb = 1`)와 컨트롤러용 IAM Role(IRSA)까지만 제공합니다.
   * 실제 **ALB와 Target Group 생성·수정은 쿠버네티스 내부의 AWS Load Balancer Controller가 전담**하도록 하여, 배포 설정(Ingress YAML) 변경 시 테라폼 상태(State)가 깨지는 문제를 방지합니다.
3. **Terraform과 Argo CD(GitOps)의 경계**:
   * **Terraform**은 EKS 클러스터와 노드(바닥 공사)까지만 책임지고, 클러스터 내부에 뜨는 애플리케이션 파드(Deployment, Service, ConfigMap, HPA)는 **Argo CD**가 Git 저장소를 바라보며 관리합니다.
