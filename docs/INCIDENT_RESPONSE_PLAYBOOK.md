# 🛡️ AWS IAM 자격 증명(Key) 유출 침해사고 대응 표준 플레이북 (Incident Response Playbook)

> **긴급 보안 지침 (Golden Time 15분)**  
> AWS IAM Access Key 또는 Secret Key가 GitHub, 외부 커뮤니티, 로그 파일 등에 노출된 경우, 즉시 본 플레이북의 **[4. 긴급 격리 대응 절차]**를 가동하여 15분 이내에 키 비활성화 및 활성 세션 무력화를 완료해야 합니다.

---

## 1. 개요 및 핵심 원칙

* **문서 목적**: HealthAssistant 인프라의 AWS IAM 자격 증명 유출 시, 즉각적인 권한 회수 및 침해 확산 방지를 위한 표준 절차(SOP)를 제공합니다.
* **적용 대상**: 전사 개발자, DevOps 엔지니어, 인프라 보안 담당자
* **대응 핵심 원칙**:
  1. **삭제(Delete)보다 비활성화(Inactive) 우선**: 포렌식 및 CloudTrail 추적을 위해 키를 즉시 삭제하지 않고 `Inactive` 상태로 전환합니다.
  2. **활성 세션(STS Token) 동시 무력화**: 정적 키를 비활성화해도 이미 탈취된 임시 세션(STS)은 유효하므로, 반드시 세션을 강제 만료시킵니다.
  3. **실시간 ChatOps 공유**: 모든 대응 내역 및 자동화 실행 결과는 Discord `#healthassistant-alerts` 보안 채널로 실시간 전파합니다.
  4. **무중단 복구(Zero Downtime Recovery)**: 격리 조치 후 신규 키 발급 및 서비스 복구는 애플리케이션 다운타임 없이 안전하게 수행합니다.

---

## 2. 침해사고 심각도 등급 및 목표 대응 시간 (Severity Matrix & SLA)

| 등급 | 정의 및 대상 | 전파 범위 | 목표 격리 시간 (SLA) |
| :--- | :--- | :--- | :--- |
| **P0 (Critical)** | 루트(Root) 계정 또는 관리자(`AdministratorAccess`) 권한 키 유출, AWS Health 긴급 위험 경보 | 경영진, CISO, 보안팀, DevOps 전사 전파 | **5분 이내** (즉시 격리) |
| **P1 (High)** | 백엔드/DB/S3 프로덕션 쓰기(`Write`) 권한을 가진 IAM Key 유출 | 보안팀, 인프라팀, 백엔드 리드 | **15분 이내** |
| **P2 (Medium)** | 모니터링/조회 전용(`ReadOnly`) 권한 또는 개발(Dev) 환경 키 유출 | 보안팀, 인프라 담당자 | **1시간 이내** |

---

## 3. 침해대응 비상 연락망 및 역할 분담 (R&R)

| 역할 (Role) | 담당자 | 주 업무 | 연락처 / 채널 |
| :--- | :--- | :--- | :--- |
| **보안 총괄 (SecOps Lead)** | 보안 담당 | 침해 등급 선언, 비상 격리 승인, 대외 보고 | 보안 비상 직통 / Discord `@Security` |
| **인프라 대응 (DevOps/SRE)** | 정영석 | IAM 키 비활성화, 세션 강제 종료, CloudTrail 포렌식 | 인프라 운영 채널 / Discord `@DevOps` |
| **애플리케이션 대응 (Backend)** | 백엔드 개발팀 | 유출 소스코드 Git 커밋 히스토리 강제 삭제 (BFG/git-filter-repo) | 백엔드 채널 |
| **상황 전파** | 공통 | Discord `#healthassistant-alerts` 웹훅 자동 채널 관제 | Discord 웹훅 실시간 모니터링 |

---

## 4. [핵심] 5단계 긴급 격리 및 복구 절차 (Step-by-Step SOP)

```mermaid
flowchart TD
    Detect["1. 유출 인지 (GitHub / AWS Health / GuardDuty)"]
    Step1["Step 1. 유출된 키 Inactive 비활성화 (3분 이내)"]
    Step2["Step 2. 탈취된 STS 세션 강제 만료 (5분 이내)"]
    Step3["Step 3. 비상 격리 정책 부착 (7분 이내)"]
    Step4["Step 4. CloudTrail 행적 전수 조사 (15분 이내)"]
    Step5["Step 5. 신규 키 발급 및 서비스 정상화"]
    Report["6. Discord 결과 보고 및 종결 보고서 작성"]

    Detect --> Step1 --> Step2 --> Step3 --> Step4 --> Step5 --> Report
```

### [Step 1] 유출된 IAM 액세스 키 즉시 비활성화 (3분 이내)
* **AWS 콘솔**: IAM ➔ 사용자 ➔ 해당 유출 사용자 ➔ [보안 자격 증명] ➔ 해당 Access Key ID [비활성화 (Deactivate)] 클릭
* **AWS CLI**:
  ```powershell
  aws iam update-access-key --user-name <유출사용자명> --access-key-id <유출키ID> --status Inactive
  ```

### [Step 2] 탈취된 활성 세션(Active Sessions) 강제 만료 (5분 이내 - ★핵심)
* 키를 꺼도 해커가 이미 발급받은 임시 세션(STS)으로 공격하는 것을 방지하기 위해, 현재 시각 이전의 모든 세션을 거부하는 인라인 정책을 주입합니다:
  ```json
  {
    "Version": "2012-10-17",
    "Statement": [
      {
        "Sid": "RevokeOlderSessions",
        "Effect": "Deny",
        "Action": "*",
        "Resource": "*",
        "Condition": {
          "DateLessThan": {
            "aws:CurrentTime": "2026-11-04T22:00:00Z"
          }
        }
      }
    ]
  }
  ```

### [Step 3] 비상 격리 정책(Quarantine) 부착 (7분 이내)
* AWS 공식 격리 관리형 정책인 `AWSCompromisedKeyQuarantineV2`를 해당 사용자에게 즉시 부착하여 민감 리소스 접근을 완벽 차단합니다:
  ```powershell
  aws iam attach-user-policy --user-name <유출사용자명> --policy-arn arn:aws:iam::aws:policy/AWSCompromisedKeyQuarantineV2
  ```

### [Step 4] CloudTrail 포렌식 및 피해 범위 전수 조사 (15분 이내)
* 해커가 유출된 키로 실행한 모든 API 호출을 역추적합니다:
  ```powershell
  aws cloudtrail lookup-events --lookup-attributes AttributeKey=AccessKeyId,AttributeValue=<유출키ID> --max-items 50
  ```
* **중점 점검 체크리스트**:
  - [ ] 비인가 EC2 인스턴스(가상화폐 채굴용 GPU 인스턴스)가 생성되었는가?
  - [ ] S3 버킷의 의료/개인정보 데이터가 대량 다운로드 또는 삭제되었는가?
  - [ ] 백도어용 신규 IAM 사용자나 Access Key가 생성되었는가?
  - [ ] 보안 그룹(Security Group) 인바운드 규칙(`0.0.0.0/0`)이 무단 개방되었는가?

### [Step 5] 안전한 신규 키 재발급 및 서비스 복구 (Key Rotation & Recovery)
```mermaid
flowchart LR
    Issue["1. 신규 Key 발급<br/>(AWS Secrets Manager)"] --> Deploy["2. ECS/애플리케이션<br/>환경 변수 갱신 & 재배포"]
    Deploy --> Verify["3. 서비스 헬스체크<br/>정상 동작 검증"]
    Verify --> Detach["4. 비상 격리 정책 해제<br/>& 기존 유출 키 영구 삭제"]
```
1. **신규 Key 발급**: AWS Secrets Manager 또는 암호화 저장소에 새 키 주입
   ```powershell
   aws iam create-access-key --user-name <사용자명>
   ```
2. **애플리케이션 환경변수 갱신**: ECS Service 강제 신규 배포(`force-new-deployment`)로 무중단 적용
3. **서비스 통신 검증**: ALB Target Group 및 CloudWatch 5xx 에러 메트릭 정상 여부 확인
4. **유출 키 영구 삭제 및 격리 해제**:
   ```powershell
   # 1) 기존 유출 키 영구 삭제
   aws iam delete-access-key --user-name <유출사용자명> --access-key-id <유출키ID>

   # 2) 비상 격리 정책 분리
   aws iam detach-user-policy --user-name <유출사용자명> --policy-arn arn:aws:iam::aws:policy/AWSCompromisedKeyQuarantineV2

   # 3) STS 강제 만료 인라인 정책 삭제
   aws iam delete-user-policy --user-name <유출사용자명> --policy-name Emergency-STS-Revoke-Older-Sessions
   ```

---

## 5. 자동화 스크립트 실행 가이드 (`scripts/emergency_quarantine.ps1`)

팀원이 CLI 명령어 입력 실수 없이 **원클릭으로 1~3단계를 10초 만에 수행**할 수 있도록 자동화 스크립트가 구현되어 있습니다.

```powershell
# 1. 안전 모드 (시뮬레이션 - 시스템 영향 없음)
./scripts/emergency_quarantine.ps1 -UserName "goorm-youngseok" -DryRun

# 2. 실제 긴급 격리 실행 (실제 유출 발생 시)
./scripts/emergency_quarantine.ps1 -UserName "goorm-youngseok" -LeakedAccessKeyId "<YOUR_LEAKED_ACCESS_KEY_ID>"
```
* **자동 수행 항목**:
  1. 지정된 Access Key `Inactive` 처리
  2. 현재 시각 기준 `RevokeOlderSessions` STS 강제 만료 인라인 정책 즉시 주입
  3. `AWSCompromisedKeyQuarantineV2` 관리형 정책 부착
  4. Discord `#healthassistant-alerts`로 조치 결과 실시간 전송 (HTTP 204)

---

## 6. 재발 방지 대책 (Shift-Left Security)

1. **Git Pre-commit Hook 배포**:
   * 개발자 PC에서 커밋 시 `AKIA...` 형태의 AWS 키가 감지되면 즉시 커밋을 중단(`exit 1`)합니다.
   * 설치 경로: `.git/hooks/pre-commit`
2. **임시 자격 증명(IAM Role & OIDC) 전환**:
   * 정적 IAM User 키 사용을 전면 폐기하고, GitHub Actions OIDC 및 ECS Task Role 기반의 임시 세션 체계로 전환합니다.

---

## 7. 침해사고 종결 보고서 (Post-Mortem Template)

사고 대응 완료 후 24시간 이내에 작성하여 CISO 및 유관 부서에 공유하는 표준 양식입니다.

### [보고서 양식]
* **문서 번호**: INC-YYYYMMDD-01
* **사고 일시**: YYYY-MM-DD HH:MM KST | **종결 일시**: YYYY-MM-DD HH:MM KST
* **사고 등급**: Critical (P0) / High (P1) / Medium (P2)
* **대응 담당자**: DevOps 정영석 / SecOps

#### 1. 사건 개요 및 영향도 분석
* 유출 경로: (예: GitHub Public Repository 커밋 노출)
* 유출된 자격 증명: (예: IAM User `goorm-youngseok`, Key ID `AKIA...`)
* 피해 여부: 비인가 리소스 생성 없음 / 데이터 유출 없음 확인 (CloudTrail 포렌식 완료)

#### 2. 대응 타임라인 (Timeline)
* `T+00m`: 유출 인지 및 경보 수신
* `T+03m`: 유출 키 Inactive 비활성화 완료
* `T+05m`: STS 세션 강제 무력화 완료
* `T+07m`: 비상 격리 정책(`AWSCompromisedKeyQuarantineV2`) 부착 완료
* `T+12m`: CloudTrail 전수 감사 결과 특이사항 없음 확인
* `T+15m`: Discord 조치 완료 알림 발행 및 상황 종료

#### 3. 근본 원인 (Root Cause - 5 Whys)
* 로컬 테스트를 위해 임시로 하드코딩한 키 파일이 `.gitignore` 미등록으로 인해 원격 저장소에 Push됨.

#### 4. 재발 방지 조치 (Action Items)
* [x] 전 개발자 Git Pre-commit Hook 의무 설치
* [x] AWS Health ➔ EventBridge ➔ Discord 실시간 알림 파이프라인 상시 가동
* [ ] GitHub Actions OIDC 연동을 통한 IAM 정적 Access Key 완전 영구 폐기
