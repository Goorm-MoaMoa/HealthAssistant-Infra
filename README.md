# HealthAssistant Infrastructure as Code (Terraform)

AWS 환경에 배포된 **HealthAssistant** 클라우드 인프라를 테라폼(Terraform)으로 관리하는 프로젝트입니다.

## 파일 구성
- `provider.tf`: AWS 프로바이더(서울 리전 `ap-northeast-2`) 설정 및 기본 태그 정의
- `PROJECT_GUIDE.md`: 현재 운영 중인 AWS 아키텍처 다이어그램 및 리소스 분석 보고서
- `network.tf`: (작성 예정) VPC 및 서브넷 네트워크 정의

## 시작하기
```bash
# 1. 초기화 (플러그인 다운로드)
terraform init

# 2. 실행 계획 확인
terraform plan
```
자세한 아키텍처 정보는 `PROJECT_GUIDE.md`를 참고하세요.
