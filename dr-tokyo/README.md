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

# 2) DR Terraform 스택 배포 (RDS 스냅샷 복원 + VPC + ECS + ALB)
cd dr-tokyo
terraform init
terraform apply -var="rds_snapshot_id=<TOKYO_SNAPSHOT_ID>" -var="backend_image_tag=<TAG>" -var="db_master_password=<PASSWORD>"

# 3) Route 53 api.healthassistant.cloud Alias를 dr_alb_dns_name으로 전환
```
