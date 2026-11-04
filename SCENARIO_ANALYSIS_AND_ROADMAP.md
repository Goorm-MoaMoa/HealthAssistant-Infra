# HealthAssistant AWS 55개 장애·보안·무결성 시나리오 전수 분석 및 대응 로드맵

> **작성일**: 2026.10.28  
> **프로젝트**: HealthAssistant 인프라 및 서비스 고도화  
> **목적**: 55개 운영 장애 및 보안 위험 시나리오를 4대 영역으로 체계화하고, 구축된 모니터링 및 인프라를 활용한 구체적 해결 방안 수립

---

## 1. 4대 해결 영역 분류 개요

55개 시나리오는 성격에 따라 다음 4개 기술 레이어로 분류되어 해결됩니다:

```mermaid
flowchart TD
    subgraph Layer1 ["1. 모니터링 & 조기 탐지 (Observability)"]
        L1_1["HikariCP 커넥션 풀 고갈 탐지 (#34)"]
        L1_2["CloudWatch & Alertmanager 알림 0개 해소 (#19)"]
        L1_3["Deep 헬스체크로 좀비 컨테이너 격리 (#29)"]
        L1_4["SQS DLQ 메시지 발생 실시간 감지 (#28, #31)"]
    end

    subgraph Layer2 ["2. AWS 인프라 & 보안 통제 (IaC)"]
        L2_1["RDS Multi-AZ & 삭제방지 & PI 활성화 (#1, #2, #4)"]
        L2_2["S3 퍼블릭 차단 & 암호화 & 버전관리 (#11, #13)"]
        L2_3["CloudFront 보안 헤더 & HTTPS 전 구간 암호화 (#14, #15)"]
        L2_4["GuardDuty / Config / Security Hub 보안 감사 (#20, #21, #22)"]
    end

    subgraph Layer3 ["3. 백엔드 무결성 & 개인정보 보호 (Backend)"]
        L3_1["개인정보/토큰 마스킹 필터 (#8, #24)"]
        L3_2["Transactional Outbox 패턴 (DB ↔ SQS 일치) (#31)"]
        L3_3["멱등성(Idempotency Key) 중복 방지 (#30)"]
        L3_4["낙관적 락(@Version) 동시성 제어 (#32)"]
        L3_5["탈퇴 회원 데이터 완전 파기 스케줄러 (#9)"]
    end

    subgraph Layer4 ["4. 모바일 앱 & APK 보안 (Client)"]
        L4_1["Keystore Release 서명 & R8 난독화 (#46, #50)"]
        L4_2["EncryptedSharedPreferences 토큰 암호화 (#38, #47)"]
        L4_3["allowBackup=false & 디버그 로그 제거 (#39, #48)"]
        L4_4["Health Connect 단계별 권한 & 예외 격리 (#41, #54)"]
    end
```

---

## 2. 55개 시나리오 전수 매핑 및 해결 명세서

### [그룹 1] 데이터베이스 · 개인 · 건강정보 (1 ~ 10)

| 번호 | 시나리오명 | 해결 영역 | 구체적 해결 방안 및 기술 명세 |
| :---: | :--- | :---: | :--- |
| **1** | RDS 단일 AZ 장애로 회원·건강 데이터 서비스 중단 | **인프라** | `database.tf`에서 `multi_az = true` 전환 (예비 복제본 자동 페일오버). |
| **2** | RDS 한 대에 삭제 방지가 없어 오삭제 가능 | **인프라** | ✅ **기완료**: `database.tf`에 `deletion_protection = true` 및 `prevent_destroy = true` 설정 완료. |
| **3** | DB 로그 미수집으로 침해·오류 원인 추적 불가 | **모니터링** | `database.tf`에 `enabled_cloudwatch_logs_exports = ["postgresql", "upgrade"]` 추가하여 CloudWatch 로그 그룹으로 스트리밍. |
| **4** | Performance Insights 부재로 병목 원인 분석 지연 | **모니터링** | `performance_insights_enabled = true` 활성화 (무료 7일 보존), 슬로우 쿼리 및 잠금 대기 원인 실시간 추적. |
| **5** | 백업 7일보다 늦게 발견된 데이터 손상 복구 불가 | **인프라** | AWS Backup을 연동하여 월별/분기별 장기 스냅샷을 저비용 Cold/Glacier 스토리지로 30일~1년 자동 보존. |
| **6** | 백업은 있으나 실제 복원 실패 | **운영/검증** | 복원 검증 자동화 스크립트 구축: 월 1회 최신 스냅샷 기반 임시 테스트 DB 복원 후 헬스체크 및 자동 파기. |
| **7** | DB 계정에 과도한 권한을 부여해 전체 스키마 변조 | **데이터/보안** | 어플리케이션 전용 롤 분리 (`health_app_user`), DDL 권한(DROP, ALTER 등) 박탈, DML(SELECT, INSERT, UPDATE, DELETE)만 제한적 부여. |
| **8** | 개인정보가 로그·분석 프롬프트에 평문 기록 | **백엔드** | Logback 마스킹 필터 구현: 주민번호, 전화번호, 이메일 정규식 매칭 마스킹(`***`), LLM 프롬프트 전송 전 PII Sanitizer 통과. |
| **9** | 탈퇴 사용자의 건강정보가 계속 보존 | **백엔드** | 개인정보보호법 준수 회원 탈퇴 배치 프로세스: 탈퇴 후 30일 유예 후 건강 기록 물리적 파기 또는 익명화(Anonymization). |
| **10** | 비정상 값(음수 체중·미래 날짜)이 분석 왜곡 | **백엔드** | DTO `@Valid` Bean Validation 강화: `@Min(10)`, `@Max(300)`, `@PastOrPresent` 어노테이션으로 비정상 데이터 입력 차단. |

---

### [그룹 2] S3 · CloudFront · 웹 배포 (11 ~ 18)

| 번호 | 시나리오명 | 해결 영역 | 구체적 해결 방안 및 기술 명세 |
| :---: | :--- | :---: | :--- |
| **11** | S3 공개 차단과 OAC 적용 여부 검증 | **인프라** | ✅ **기완료**: `s3_backend.tf` 퍼블릭 차단 4대 설정 완료, 관리자 웹 버킷에 OAC(Origin Access Control) 적용 검증. |
| **12** | 버킷 쓰기 권한 오설정으로 관리자 웹 변조 | **인프라/보안** | S3 Bucket Policy에서 CI/CD 배포 파이프라인 IAM Role 외의 모든 PutObject 거부(Deny) 정책 적용. |
| **13** | 관리자 웹 버킷 버전 관리 부재로 롤백 불가 | **인프라** | S3 버킷 `versioning { status = "Enabled" }` 활성화로 배포 사고 시 1초 만에 이전 버전으로 즉시 복구. |
| **14** | CloudFront 보안 헤더 정책 부재 (XSS·클릭재킹) | **인프라** | CloudFront Response Headers Policy 적용: `X-Frame-Options: DENY`, `X-Content-Type-Options: nosniff`, `Strict-Transport-Security`. |
| **15** | CloudFront ➔ ALB 구간 평문(HTTP) 전송 존재 | **인프라** | CloudFront Origin Protocol Policy를 `HTTPS Only`로 강제하고, ALB 443 포트와 ACM SSL 인증서로 전 구간 암호화. |
| **16** | 오래된 캐시가 배포 후에도 제공되어 장애 지속 | **CI/CD** | 웹 배포 스크립트 마지막 단계에 `aws cloudfront create-invalidation --distribution-id ... --paths "/*"` 자동 실행. |
| **17** | 불필요한 HTTP Method 허용으로 임의 조작 | **인프라/ALB** | CloudFront 및 ALB 리스너에서 허용 HTTP 메서드를 `GET, HEAD, POST, PUT, DELETE, PATCH, OPTIONS`로 제한 (TRACE/TRACK 차단). |
| **18** | 도메인·인증서 갱신 실패로 접속 중단 | **모니터링** | ACM 인증서는 Route53 DNS 자동 갱신 검증, 프로메테우스 Blackbox Exporter로 SSL 인증서 만료 30일 전 슬랙 경보 설정. |

---

### [그룹 3] 로그 · 탐지 · 감사 · 대응 (19 ~ 26)

| 번호 | 시나리오명 | 해결 영역 | 구체적 해결 방안 및 기술 명세 |
| :---: | :--- | :---: | :--- |
| **19** | CloudWatch 경보 0개로 장애 미탐지 | **모니터링** | ⭐ **1순위**: Prometheus Alertmanager & CloudWatch 경보 구축 ➔ Slack/Discord 실시간 웹훅 연동. |
| **20** | GuardDuty 비활성으로 계정·네트워크 위협 공백 | **인프라/보안** | AWS GuardDuty 활성화 (악성 IP 통신, 비정상 IAM 행위, 포트 스캐닝 탐지 및 SNS 알림). |
| **21** | AWS Config 비활성으로 설정 변경 이력 공백 | **인프라/보안** | AWS Config 활성화: S3 퍼블릭 오픈 방지, SG 0.0.0.0/0 SSH 차단 등 필수 준수 룰(Rule) 감사. |
| **22** | Security Hub 미사용으로 보안 우선순위화 실패 | **인프라/보안** | AWS Security Hub 활성화: CIS AWS Foundations Benchmark 표준 기반 보안 점수 산출 및 취약점 통합 대시보드. |
| **23** | 로그 보존 기간 미설정으로 비용 계속 증가 | **인프라** | CloudWatch Log Group 전체에 `retention_in_days = 30` (운영 로그 30일 보존 후 자동 삭제) 일괄 적용. |
| **24** | 로그에 개인정보·토큰이 포함되어 2차 유출 | **백엔드** | Spring WebFilter 레벨에서 Authorization 헤더, 패스워드 파라미터 로깅 제외 마스킹 구현. |
| **25** | 애플리케이션·ALB·RDS 로그 연결 불가로 추적 지연 | **모니터링** | ALB의 `X-Amzn-Trace-Id`를 백엔드 MDC(Mapped Diagnostic Context)에 주입하여 모든 분산 로그에 공통 Trace ID 부여. |
| **26** | 침해 대응 절차 부재로 키 유출 시 대응 지연 | **운영/가이드** | 침해 대응 런북(Playbook) 수립: AWS IAM 키 즉시 비활성화(`Deactivate`), GitGuardian 키 스캔, 세션 강제 종료 절차 매뉴얼화. |

---

### [그룹 4] 가용성 · 성능 · 트랜잭션 무결성 (27 ~ 36)

| 번호 | 시나리오명 | 해결 영역 | 구체적 해결 방안 및 기술 명세 |
| :---: | :--- | :---: | :--- |
| **27** | 백엔드 단일 인스턴스 장애로 전체 API 중단 | **인프라/ECS** | `ecs.tf`의 `desired_count`를 2개 이상으로 증설하고 멀티 AZ(`public_a`, `public_c`)에 분산 배치. |
| **28** | 분석 서버 단일 장애로 건강 분석·코칭 중단 | **모니터링/ECS** | AI 워커 컨테이너 헬스체크 및 SQS 백로그 모니터링, 메시지 누적 시 ECS Auto Scaling 트리거. |
| **29** | 피상적 헬스체크로 DB 장애 서버로 트래픽 라우팅 | **백엔드/ALB** | ⭐ **핵심**: Spring Boot Actuator의 `/actuator/health`를 ALB 타겟그룹 헬스체크로 연결 (DB 통신 실패 시 비정상 격리). |
| **30** | 재시도로 인바디·웨어러블 기록 중복 저장 | **백엔드** | 멱등성 보장: 클라이언트 요청 시 `Idempotency-Key` 헤더 수신, Redis 또는 DB Unique 제약 조건(`user_id + measured_at`)으로 중복 차단. |
| **31** | DB 저장 성공 후 분석 요청 실패로 상태 불일치 | **백엔드/SQS** | Transactional Outbox 패턴 적용: DB 저장 트랜잭션과 Outbox 테이블 저장을 원자적으로 묶고, 실패 시 SQS 자동 재시도 및 DLQ 격리. |
| **32** | 동시 수정으로 최신 건강 기록이 이전 값에 덮어쓰기 | **백엔드** | JPA `@Version`을 이용한 낙관적 락(Optimistic Lock) 구현 (버전 충돌 시 `OptimisticLockException` 후 재조회 갱신). |
| **33** | 외부 Cognito 장애로 기존 사용자 서비스 이용 불가 | **백엔드** | JWT 검증 시 매번 Cognito를 호출하지 않고 JWKS 공개키를 백엔드 메모리에 캐싱(TTL 24시간)하여 로컬에서 자체 검증. |
| **34** | DB 연결 풀(HikariCP) 고갈로 모든 API 타임아웃 | **모니터링** | ⭐ **핵심**: Actuator `hikaricp_connections_pending > 0` 또는 `active >= 8` 1분 지속 시 슬랙 비상 알림. |
| **35** | 잘못된 배포가 동시에 전체 서버에 반영 | **인프라/ECS** | ✅ **기완료**: `ecs.tf`의 `deployment_circuit_breaker { rollback = true }` 및 최소 정상 퍼센트 100% 롤링 배포 적용. |
| **36** | 리전 장애 시 서울 리전에만 있어 장기 중단 | **인프라/DR** | RTO/RPO 정의 및 크로스 리전 백업: S3 버킷 도쿄 리전 복제 또는 테라폼 코드로 타 리전 즉시 재배포 가능 상태 유지. |

---

### [그룹 5 & 6] 모바일 앱 · 배포 · APK 보안 심화 (37 ~ 55)

| 번호 | 시나리오명 | 해결 영역 | 구체적 해결 방안 및 기술 명세 |
| :---: | :--- | :---: | :--- |
| **37** | 모바일 운영 URL 주입 실패 시 개발 HTTP 주소 빌드 | **모바일 CI/CD** | 빌드 스크립트 유효성 검사: Release 빌드 시 환경변수 `API_BASE_URL`이 `https://api.healthassistant.cloud`가 아니면 빌드 실패 중단. |
| **38, 47**| 토큰·개인정보가 단말에 평문 저장 (AsyncStorage) | **모바일 보안** | `AsyncStorage` 전면 배제 ➔ Android Keystore 기반 `react-native-keychain` 또는 `expo-secure-store` 암호화 저장소 필수 적용. |
| **39** | 로그캣에 JWT·건강정보가 출력되어 유출 | **모바일 보안** | Proguard/R8 룰에 `assumenosideeffects class android.util.Log { *; }` 추가하여 릴리즈 빌드에서 모든 LogCat 출력 제거. |
| **40, 46**| 디버그 서명 및 위변조 APK 접근 | **모바일 보안** | ✅ **기완료**: AWS CodeBuild에서 정식 `release-key.keystore` 서명 적용, 백엔드에 앱 패키지명/서명 해시 검증 도입. |
| **41, 54**| Health Connect 권한 거부 시 앱 반복 실패 | **모바일 앱** | 권한 분할 요청(Granular Request): 걸음 수, 심박수 등을 단계별로 요구하고, 거부 시 안내 UI 표시 후 앱 크래시 방지. |
| **42** | 수면·심박 데이터 공백을 0으로 해석해 위험 왜곡 | **백엔드/앱** | 데이터 결측치 처리 규칙: 센서 미착용/통신 공백은 `null` 또는 `UNAVAILABLE`로 처리하여 평균/통계 연산에서 제외. |
| **43** | 분석 결과를 의료 진단처럼 표현해 사용자 오판 | **UI/UX/법무** | 모든 AI 분석 화면 상/하단에 *"본 분석은 의료 진단이 아니며, 의사의 처방을 대신할 수 없습니다"* 법적 고지(Disclaimer) 명시. |
| **44** | 인프라가 수동 구성되어 환경 재현 불가 | **인프라** | ✅ **기완료**: 테라폼 전 자원 코드화 및 S3 원격 백엔드, GitHub `HealthAssistant-Infra` 저장소 구축 완료. |
| **45** | 보안 변경을 검증 없이 적용해 서비스 장애 발생 | **운영/CI** | Pull Request 시 `terraform plan` 자동 실행 및 스테이징 환경 선검증 후 운영 반영 절차 준수. |
| **48** | Android 애플리케이션 백업 허용으로 데이터 노출 | **모바일 보안** | `AndroidManifest.xml`에 `android:allowBackup="false"` 명시하여 `adb backup` 등 비인가 백업 완전 차단. |
| **49** | 불필요한 위험 권한(외부저장소, 오버레이) 포함 | **모바일 보안** | 매니페스트 권한 다이어트: 헬스 커넥트 연동에 필요한 최소 권한만 선언하고 불필요 권한 삭제. |
| **50** | 코드 축소·난독화 비활성으로 디컴파일 취약 | **모바일 보안** | `build.gradle`에서 `minifyEnabled true`, `shrinkResources true` 활성화 (R8 난독화 적용). |
| **51** | 사용자 정의 딥링크(`mobile://`) 가로채기 | **모바일 보안** | 커스텀 스킴 대신 Android App Links (도메인 검증 `.well-known/assetlinks.json`) 적용. |
| **52** | 루팅·후킹(Frida) 환경에서 데이터 변조 | **모바일 보안** | Free/Open 라이브러리(JailMonkey / RootBeer)로 루팅 및 디버거 연결 탐지 시 앱 실행 차단 또는 경고. |
| **53** | 중간자 공격(MITM) 및 통신 가로채기 | **모바일 보안** | `network_security_config.xml`에 Cleartext(HTTP) 완전 차단 (`cleartextTrafficPermitted="false"`) 적용. |
| **55** | 취약한 모바일 오픈소스 의존성 공급망 공격 | **모바일 CI/CD** | GitHub Dependabot 활성화 및 빌드 전 `npm audit` / `gradle dependencyCheck` 취약점 검사 자동화. |

---

## 3. 모니터링 고도화와 직접 연결되는 실천 로드맵 (Action Steps)

우리가 구축한 모니터링 EC2 서버(`43.203.182.126`)를 중심으로 **즉시 해결할 수 있는 3단계 실행 계획**입니다:

### Phase 1. 비상 알림(Alerting) 체계 완성 (시나리오 #19, #34, #28, #31 직결)
1. **Slack / Discord Webhook 채널 생성**: 팀원들이 모니터링 알림을 실시간으로 수신할 웹훅 URL 발급.
2. **Prometheus Alert Rules 작성**:
   * `HikariCPConnectionExhaustion`: `hikaricp_connections_pending > 0` (1분 지속 시 P1 알림)
   * `AnalysisDLQMessageDetected`: `aws_sqs_approximate_number_of_messages_visible{queue_name="healthassistant-analysis-dlq"} > 0` (P1 알림)
   * `HighHttp5xxErrorRate`: `rate(http_server_requests_seconds_count{status=~"5.."}[1m]) > 0.05` (P2 알림)
3. **Alertmanager 배포 및 그라파나 알림 채널 연동**.

### Phase 2. 가용성 & 헬스체크 고도화 (시나리오 #18, #29 직결)
1. **Blackbox Exporter 도입**: 외부에서 `https://api.healthassistant.cloud/api/health-check`를 10초마다 찔러서 실제 응답 속도 및 가용성(Uptime 99.9%) 측정.
2. **SSL 인증서 만료 감시**: `probe_ssl_earliest_cert_expiry - time() < 86400 * 30` (30일 이내 만료 경보).
3. **Deep Health Check 연동**: 백엔드 Actuator `/actuator/health`와 ALB 타겟그룹 검증 연계.

### Phase 3. 로그 중앙화 및 추적 (시나리오 #3, #23, #25 직결)
1. **Loki / Promtail 추가**: 백엔드 스프링부트 컨테이너 로그 및 ALB 액세스 로그를 수집.
2. **Trace ID 기반 분산 추적**: ALB `X-Amzn-Trace-Id`를 로그에 인덱싱하여 단일 요청 흐름 시각화.
3. **로그 보존 주기 30일 설정**: CloudWatch 및 Loki 스토리지 비용 폭증 방지.
