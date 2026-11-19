# HealthAssistant DR (Tokyo ap-northeast-1) Backup & Restore Runbook

- **전략**: Backup & Restore (평상시 타 리전 컴퓨팅 비용 0원, 데이터·이미지·상태만 교차 리전 복제 후 장애 시 IaC로 복원)
- **목표 지표**: RTO 30~60분 / RPO 24시간(RDS 일일 자동 스냅샷) ~ 실시간(ECR 푸시·S3 동기화 시)

## 1. 사전 복제 요소
1. **RDS PostgreSQL (`goormdb-private`)**: 암호화 KMS 키(`alias/aws/rds`) 지정 후 도쿄(`ap-northeast-1`)로 스냅샷 복사
2. **ECR (`healthassistant-backend`, `healthassistant-analysis`)**: 서울 → 도쿄 Cross-Region Replication(CRR)
3. **S3 Terraform State (`healthassistant-tfstate-522448739569`)**: 도쿄 DR S3 버킷으로 버전/암호화 유지 동기화

## 2. 서울 리전 장기 장애 시 도쿄 복구 절차
```powershell
# 1) 도쿄 최신 복제 스냅샷 확인
aws rds describe-db-snapshots --region ap-northeast-1 --query "DBSnapshots[-1].DBSnapshotIdentifier"

# 2) DR Terraform 스택 배포 (RDS 스냅샷 복원 + VPC + ECS + ALB + SSM 시크릿 + CloudWatch 로그)
cd dr-tokyo
terraform init
terraform apply `
  -var="rds_snapshot_id=<TOKYO_SNAPSHOT_ID>" `
  -var="backend_image_tag=<TAG>" `
  -var="db_master_password=<PASSWORD>" `
  -var="acm_certificate_arn=<TOKYO_ACM_CERT_ARN>" # 선택 (미입력 시 HTTP 80 폴백)
  # 필요 시 -var="cognito_sync_secret=..." -var="firebase_credentials=..." 추가 가능

# 3) Route 53 api.healthassistant.cloud Alias를 dr_alb_dns_name으로 전환
```

## 3. 운영(`ap-northeast-2`) 대비 보안·정합성 반영 항목
- **Swagger / OpenAPI 비공개**: `SPRINGDOC_API_DOCS_ENABLED=false`, `SPRINGDOC_SWAGGER_UI_ENABLED=false` 기본 주입
- **ALB 보안 규칙**: `acm_certificate_arn` 지정 시 HTTPS 443(TLS 1.3) + HTTP 80→443 리다이렉트 활성화, 비허용 HTTP 메서드(`PROPFIND/TRACE/TRACK/CONNECT/MKCOL`) 405 차단
- **시크릿 보호**: `DB_PASSWORD` 및 선택 시크릿을 평문 env 대신 도쿄 SSM Parameter Store(`SecureString`)로 저장 후 ECS `secrets`로 주입
- **가시성 및 안정성**: `/ecs/healthassistant-dr-backend-task` CloudWatch 로그 그룹(14일 보존), `health_check_grace_period_seconds = 180`, `availability_zone_rebalancing = "ENABLED"` 적용
