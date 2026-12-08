# ==============================================================================
# CloudWatch 핵심 4대 장애 경보 + SNS + Lambda ➔ Discord 실시간 알림 파이프라인
# ==============================================================================

# ------------------------------------------------------------------------------
# 1. 통합 알림용 SNS 토픽
# ------------------------------------------------------------------------------
resource "aws_sns_topic" "unified_alerts" {
  name = "healthassistant-unified-alerts"

  tags = {
    Name        = "healthassistant-unified-alerts"
    Environment = "prod"
    Purpose     = "DiscordMonitoringAlerts"
  }
}

# ------------------------------------------------------------------------------
# 2. Discord 웹훅 발송용 초경량 Lambda 함수 (Python 3.12)
# ------------------------------------------------------------------------------

# Lambda 파이썬 소스코드 아카이빙 (zip)
data "archive_file" "discord_lambda_zip" {
  type        = "zip"
  output_path = "${path.module}/lambda_discord.zip"

  source {
    content = <<-PY
import json
import os
import urllib.request
from datetime import datetime, timezone, timedelta

WEBHOOK_URL = os.environ.get("DISCORD_WEBHOOK_URL")
KST = timezone(timedelta(hours=9))

def format_kst(timestamp_str):
    if not timestamp_str:
        return "N/A"
    try:
        clean_ts = timestamp_str.replace("Z", "+00:00")
        if "+0000" in clean_ts:
            clean_ts = clean_ts.replace("+0000", "+00:00")
        dt_utc = datetime.fromisoformat(clean_ts)
        dt_kst = dt_utc.astimezone(KST)
        return dt_kst.strftime("%Y-%m-%d %H:%M:%S KST")
    except Exception:
        return datetime.now(KST).strftime("%Y-%m-%d %H:%M:%S KST")

def lambda_handler(event, context):
    if not WEBHOOK_URL:
        print("DISCORD_WEBHOOK_URL not configured")
        return {"statusCode": 500, "body": "Webhook URL missing"}

    for record in event.get("Records", []):
        sns_msg_raw = record.get("Sns", {}).get("Message", "{}")
        try:
            msg = json.loads(sns_msg_raw)
        except Exception:
            msg = {
                "AlarmName": "AWS 알림",
                "NewStateValue": "INFO",
                "NewStateReason": str(sns_msg_raw)
            }

        alarm_name = msg.get("AlarmName", "알 수 없는 경보")
        state = msg.get("NewStateValue", "UNKNOWN")
        reason = msg.get("NewStateReason", "원인 미상")
        desc = msg.get("AlarmDescription", "설명 없음")
        timestamp = msg.get("StateChangeTime", "")
        formatted_time = format_kst(timestamp)

        is_alarm = state == "ALARM"
        color = 0xED4245 if is_alarm else (0x57F287 if state == "OK" else 0xFEE75C)
        status_emoji = "🚨" if is_alarm else ("🟢" if state == "OK" else "⚠️")
        title = f"{status_emoji} [CloudWatch {state}] {alarm_name}"

        payload = {
            "embeds": [
                {
                    "title": title,
                    "description": desc,
                    "color": color,
                    "fields": [
                        {"name": "상태", "value": f"**{state}**", "inline": True},
                        {"name": "발생 시각 (한국 시간)", "value": formatted_time, "inline": True},
                        {"name": "상세 원인", "value": reason[:1000] if reason else "N/A", "inline": False}
                    ],
                    "footer": {"text": "HealthAssistant 실시간 인프라 모니터링 시스템"}
                }
            ]
        }

        req = urllib.request.Request(
            WEBHOOK_URL,
            data=json.dumps(payload).encode("utf-8"),
            headers={
                "Content-Type": "application/json",
                "User-Agent": "AWS-Lambda-Discord-Alert-Bot"
            }
        )
        try:
            with urllib.request.urlopen(req) as resp:
                print(f"Discord sent successfully: {resp.status}")
        except Exception as e:
            print(f"Error sending to Discord: {e}")

    return {"statusCode": 200, "body": "OK"}
PY
    filename = "lambda_function.py"
  }
}

# Lambda 실행용 IAM 역할
resource "aws_iam_role" "discord_lambda_role" {
  name = "healthassistant-discord-alert-lambda-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "discord_lambda_basic" {
  role       = aws_iam_role.discord_lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# Discord 웹훅 URL 민감 변수 (TF_VAR_discord_webhook_url 환경변수 사용, Git 저장 금지)
variable "discord_webhook_url" {
  type        = string
  sensitive   = true
  default     = ""
  description = "Discord 알림 봇 웹훅 URL (TF_VAR_discord_webhook_url 환경변수 사용, Git 저장 금지)"
}

# Lambda 함수 본체
resource "aws_lambda_function" "discord_alert" {
  function_name    = "healthassistant-discord-alert-bot"
  role             = aws_iam_role.discord_lambda_role.arn
  handler          = "lambda_function.lambda_handler"
  runtime          = "python3.12"
  timeout          = 10
  filename         = data.archive_file.discord_lambda_zip.output_path
  source_code_hash = data.archive_file.discord_lambda_zip.output_base64sha256

  environment {
    variables = {
      DISCORD_WEBHOOK_URL = var.discord_webhook_url
    }
  }

  lifecycle {
    ignore_changes = [environment]
  }

  tags = {
    Name = "healthassistant-discord-alert-bot"
  }
}

# SNS ➔ Lambda 트리거 구독
resource "aws_sns_topic_subscription" "discord_lambda_sub" {
  topic_arn = aws_sns_topic.unified_alerts.arn
  protocol  = "lambda"
  endpoint  = aws_lambda_function.discord_alert.arn
}

# SNS가 Lambda를 호출할 수 있는 권한
resource "aws_lambda_permission" "allow_sns_invoke" {
  statement_id  = "AllowExecutionFromSNS"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.discord_alert.function_name
  principal     = "sns.amazonaws.com"
  source_arn    = aws_sns_topic.unified_alerts.arn
}

# ------------------------------------------------------------------------------
# 3. 핵심 4대 장애 감시 CloudWatch 경보
# ------------------------------------------------------------------------------

# [경보 1] 백엔드 ALB SSL 인증서 만료 30일 전 경보 (도메인/인증서 중단 방지 - 서울 리전)
resource "aws_cloudwatch_metric_alarm" "acm_expiry_alarm" {
  alarm_name          = "acm-certificate-expiry-alarm"
  comparison_operator = "LessThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "DaysToExpiry"
  namespace           = "AWS/CertificateManager"
  period              = 86400 # 1일
  statistic           = "Minimum"
  threshold           = 30 # 30일 이하 시 발령
  alarm_description   = "HealthAssistant 백엔드 SSL/TLS 인증서 만료가 30일 이내로 임박했습니다. 갱신 상태를 점검하세요."

  dimensions = {
    CertificateArn = "arn:aws:acm:ap-northeast-2:522448739569:certificate/faef4d95-dc0b-4e72-98f3-bc0ec3d352c1"
  }

  alarm_actions = [aws_sns_topic.unified_alerts.arn]
  ok_actions    = [aws_sns_topic.unified_alerts.arn]
}

# ------------------------------------------------------------------------------
# [프론트엔드] CloudFront SSL 인증서 만료 감시 (us-east-1 버지니아 북부 리전)
# ------------------------------------------------------------------------------
# us-east-1 전용 SNS 알림 토픽 (CloudWatch 알람은 동일 리전의 SNS만 호출 가능)
resource "aws_sns_topic" "frontend_alerts_us_east_1" {
  provider = aws.us_east_1
  name     = "healthassistant-frontend-alerts-us-east-1"

  tags = {
    Name    = "healthassistant-frontend-alerts-us-east-1"
    Purpose = "CloudFrontCertificateAlerts"
  }
}

# us-east-1 SNS ➔ 서울 리전 Lambda 트리거 구독 (크로스 리전 연동)
resource "aws_sns_topic_subscription" "frontend_discord_lambda_sub" {
  provider  = aws.us_east_1
  topic_arn = aws_sns_topic.frontend_alerts_us_east_1.arn
  protocol  = "lambda"
  endpoint  = aws_lambda_function.discord_alert.arn
}

# Lambda에 us-east-1 SNS 호출 권한 허용
resource "aws_lambda_permission" "allow_us_east_1_sns_invoke" {
  statement_id  = "AllowExecutionFromUSEast1SNS"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.discord_alert.function_name
  principal     = "sns.amazonaws.com"
  source_arn    = aws_sns_topic.frontend_alerts_us_east_1.arn
}

# [경보 1-2] 프론트엔드 CloudFront SSL 인증서 만료 30일 전 경보 (us-east-1)
resource "aws_cloudwatch_metric_alarm" "acm_frontend_expiry_alarm" {
  provider            = aws.us_east_1
  alarm_name          = "acm-frontend-certificate-expiry-alarm"
  comparison_operator = "LessThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "DaysToExpiry"
  namespace           = "AWS/CertificateManager"
  period              = 86400 # 1일
  statistic           = "Minimum"
  threshold           = 30 # 30일 이하 시 발령
  alarm_description   = "HealthAssistant 프론트엔드(관리자 웹) SSL/TLS 인증서 만료가 30일 이내로 임박했습니다. 갱신 상태를 점검하세요."

  dimensions = {
    CertificateArn = "arn:aws:acm:us-east-1:522448739569:certificate/b073cef1-8295-47d2-949d-a1182bd7eed8"
  }

  alarm_actions = [aws_sns_topic.frontend_alerts_us_east_1.arn]
  ok_actions    = [aws_sns_topic.frontend_alerts_us_east_1.arn]
}

# [경보 2] 백엔드 5XX 서버 에러 발생 감시 (사용자 신고 전 감지)
resource "aws_cloudwatch_metric_alarm" "alb_5xx_alarm" {
  alarm_name          = "alb-backend-5xx-error-alarm"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "HTTPCode_Target_5XX_Count"
  namespace           = "AWS/ApplicationELB"
  period              = 60 # 1분
  statistic           = "Sum"
  threshold           = 1 # 1분간 5xx 에러가 1건 이상 발생 시 즉시 발령
  treat_missing_data  = "notBreaching"
  alarm_description   = "백엔드 API에서 5XX 서버 에러가 발생했습니다. 사용자 장애 신고 전 신속히 점검하세요."

  dimensions = {
    LoadBalancer = aws_lb.main.arn_suffix
    TargetGroup  = aws_lb_target_group.backend_ecs.arn_suffix
  }

  alarm_actions = [aws_sns_topic.unified_alerts.arn]
  ok_actions    = [aws_sns_topic.unified_alerts.arn]
}

# [경보 3] ECS 컨테이너 헬스체크 실패 감시 (비정상 호스트 감지)
resource "aws_cloudwatch_metric_alarm" "alb_unhealthy_hosts_alarm" {
  alarm_name          = "alb-unhealthy-hosts-alarm"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "UnHealthyHostCount"
  namespace           = "AWS/ApplicationELB"
  period              = 60 # 1분
  statistic           = "Maximum"
  threshold           = 1 # 비정상 컨테이너가 1대 이상 발생 시 즉시 발령
  treat_missing_data  = "notBreaching"
  alarm_description   = "ALB 타겟 그룹의 ECS Fargate 컨테이너 헬스체크가 실패했습니다. 컨테이너 상태를 확인하세요."

  dimensions = {
    LoadBalancer = aws_lb.main.arn_suffix
    TargetGroup  = aws_lb_target_group.backend_ecs.arn_suffix
  }

  alarm_actions = [aws_sns_topic.unified_alerts.arn]
  ok_actions    = [aws_sns_topic.unified_alerts.arn]
}

# [경보 4] RDS 데이터베이스 커넥션 과부하 감시 (DB 마비 사전 감지)
resource "aws_cloudwatch_metric_alarm" "rds_high_connections_alarm" {
  alarm_name          = "rds-high-connections-alarm"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "DatabaseConnections"
  namespace           = "AWS/RDS"
  period              = 60 # 1분
  statistic           = "Average"
  threshold           = 80 # 활성 커넥션 80개 초과 시 발령 (HikariCP 풀 고갈 감지)
  alarm_description   = "RDS PostgreSQL 활성 커넥션 수가 위험 수치(80개)를 초과했습니다. HikariCP 커넥션 풀을 확인하세요."

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.main.identifier
  }

  alarm_actions = [aws_sns_topic.unified_alerts.arn]
  ok_actions    = [aws_sns_topic.unified_alerts.arn]
}

# [경보 5] ALB 백엔드 평균 응답 시간 지연 감시 (1.0초 초과 시 병목 조기 경보)
resource "aws_cloudwatch_metric_alarm" "alb_response_time_alarm" {
  alarm_name          = "alb-backend-response-time-high"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "TargetResponseTime"
  namespace           = "AWS/ApplicationELB"
  period              = 60
  statistic           = "Average"
  threshold           = 1.0 # 평균 응답 시간 1.0초 초과 시 발령
  treat_missing_data  = "notBreaching"
  alarm_description   = "백엔드 ALB 평균 응답 시간이 1.0초를 초과했습니다. HikariCP 또는 DB 병목 여부를 점검하세요."

  dimensions = {
    LoadBalancer = aws_lb.main.arn_suffix
  }

  alarm_actions = [aws_sns_topic.unified_alerts.arn]
  ok_actions    = [aws_sns_topic.unified_alerts.arn]
}

# [경보 6] ECS 백엔드 CPU 고부하 감시 (80% 초과 시 Discord 알림)
resource "aws_cloudwatch_metric_alarm" "ecs_backend_cpu_alarm" {
  alarm_name          = "ecs-backend-cpu-high-alarm"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "CPUUtilization"
  namespace           = "AWS/ECS"
  period              = 60
  statistic           = "Average"
  threshold           = 80.0
  treat_missing_data  = "notBreaching"
  alarm_description   = "백엔드 ECS 컨테이너 평균 CPU 사용률이 80%를 초과했습니다. 오토스케일링 진행 상태를 확인하세요."

  dimensions = {
    ClusterName = aws_ecs_cluster.main.name
    ServiceName = aws_ecs_service.backend.name
  }

  alarm_actions = [aws_sns_topic.unified_alerts.arn]
  ok_actions    = [aws_sns_topic.unified_alerts.arn]
}
