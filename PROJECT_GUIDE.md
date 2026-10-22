# HealthAssistant 인프라 및 테라폼 프로젝트 가이드

본 문서는 현재 AWS에 운영 중인 **HealthAssistant** 인프라 분석 결과와 테라폼(IaC) 관리 가이드를 담고 있습니다.

---

## 1. AWS 환경 정보 요약
* **AWS 계정 ID**: `522448739569`
* **사용자**: `goorm-youngseok`
* **기본 리전**: `ap-northeast-2` (서울)
* **도메인**: `healthassistant.cloud` (Route53 호스팅 영역 ID: `Z09409391JBVHIE8LTELQ`)

---

## 2. 기존 인프라 아키텍처

```mermaid
flowchart TD
    User(["사용자 / 클라이언트"])

    subgraph DNS_CDN ["DNS & CDN 계층"]
        R53["Route53 (healthassistant.cloud)"]
        CF["CloudFront (d1kiij9o8chyr4.cloudfront.net)"]
        S3_Web[("S3 정적 웹 호스팅<br/>healthassistant-admin-web")]
    end

    subgraph Network ["VPC (vpc-0ab5a605a25fbdc83)"]
        ALB["Application Load Balancer<br/>(alb-healthassistant)"]
        
        subgraph ECS_Cluster ["ECS Cluster (healthassistant-cluster)"]
            ECS_BE["Backend Service<br/>(healthassistant-backend-service)"]
            ECS_Worker["Analysis Worker Service<br/>(healthassistant-analysis-worker-service)"]
        end

        subgraph Database ["Database 계층"]
            RDS[("RDS PostgreSQL<br/>(goormdb-private / db.t3.micro)")]
        end
    end

    subgraph Registry_CICD ["CI/CD & 이미지 저장소"]
        ECR1["ECR: healthassistant-backend"]
        ECR2["ECR: healthassistant-analysis"]
        CodePipe["CodePipeline"]
    end

    User -->|"www.healthassistant.cloud"| R53
    User -->|"api.healthassistant.cloud"| R53
    R53 -->|"정적 웹 요청"| CF --> S3_Web
    R53 -->|"API 요청"| ALB
    ALB -->|"대상 그룹: tg-backend-ecs-8080"| ECS_BE
    ECS_BE --> RDS
    ECS_Worker --> RDS
    ECR1 -.->|컨테이너 배포| ECS_BE
    ECR2 -.->|컨테이너 배포| ECS_Worker
```

---

## 3. 스캔된 주요 AWS 리소스 목록

### 1) 네트워크 & 보안
* **기본 VPC**: `vpc-0ab5a605a25fbdc83` (`172.31.0.0/16`)
* **서브넷**:
  * `Private-Subnet-A`: `subnet-0450368efc06875de` (`172.32.100.0/24`, `ap-northeast-2a`)
  * `Private-Subnet-C`: `subnet-01e4855e69c40667b` (`172.32.200.0/24`, `ap-northeast-2c`)
  * 기본 서브넷: `subnet-0cada00e5c0c11e0d`, `subnet-0f45ea726a2db878e`, `subnet-0d04d1adcadd91d3b`
* **인터넷 게이트웨이**: `igw-0e66bb91fa9d996ba` (`goorm-test`)
* **보안 그룹**:
  * `alb-sg`: `sg-0c4069ebf11daefe4` (ALB 인바운드 80/443 허용)
  * `sg_backend`: `sg-05d7cb01fc032bfab` (ECS 백엔드 서비스)
  * `healthassistant-worker-sg`: `sg-0cd7cb7dc8059851b` (분석 워커 서비스)
  * `RDS-PostgreSQL`: `sg-0d922d5094c7658cb` (백엔드에서 5432 포트 접근 허용)

### 2) 컴퓨팅 (ECS & EC2)
* **ECS 클러스터**: `healthassistant-cluster`
  * 서비스 1: `healthassistant-backend-service` (API 서버)
  * 서비스 2: `healthassistant-analysis-worker-service` (분석 워커)
* **ECR 저장소**:
  * `healthassistant-backend`
  * `healthassistant-analysis`
* **EC2 인스턴스 (중지 상태)**:
  * `HealthAssistant-Backend`: `i-05b67c553509ea109` (t3.small)
  * `healthassistant-analysis-server`: `i-0fde482d31c01bce2` (t3.micro)

### 3) 로드 밸런서 (ALB)
* **ALB**: `alb-healthassistant`
* **타겟 그룹**:
  * `tg-backend-ecs-8080`: 포트 8080 (IP 타겟) -> ECS 백엔드 연결

### 4) 데이터베이스 (RDS)
* **식별자**: `goormdb-private`
* **엔진**: PostgreSQL (`db.t3.micro`, 20GB, Single-AZ)
* **엔드포인트**: `goormdb-private.c3q20q226x7t.ap-northeast-2.rds.amazonaws.com`

### 5) 프론트엔드 및 DNS
* **S3 버킷**: `healthassistant-admin-web`
* **CloudFront 배포**: `E2ZOH1DMBPO0KX` (`d1kiij9o8chyr4.cloudfront.net`)
* **Route53 레코드**:
  * `www.healthassistant.cloud` -> CloudFront
  * `api.healthassistant.cloud` -> ALB

---

## 4. 테라폼 프로젝트 구조 및 진행 단계

### 파일 구조 (추천안)
```text
healthassistant-infra/
├── provider.tf            # AWS 프로바이더 및 기본 태그 설정 (완료)
├── PROJECT_GUIDE.md       # 본 인프라 분석 보고서 및 가이드 (완료)
├── network.tf             # VPC, 서브넷, 인터넷 게이트웨이
├── security.tf            # 보안 그룹 정의
├── database.tf            # RDS PostgreSQL 정의
├── alb.tf                 # ALB 및 타겟 그룹
├── ecs.tf                 # ECS 클러스터 및 서비스
└── frontend.tf            # S3 웹 및 CloudFront
```

### 다음 작업 계획
1. `network.tf`에 기존 VPC 및 서브넷 데이터/리소스 정의
2. 기존 리소스와의 안전한 연결 (Terraform import)
