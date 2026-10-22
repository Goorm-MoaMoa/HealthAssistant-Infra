# ==============================================================================
# HealthAssistant SQS (메시지 대기열) 및 DLQ (데드 레터 큐)
# ==============================================================================

# ------------------------------------------------------------------------------
# 1. 데드 레터 큐 (Dead Letter Queue - DLQ)
#    AI 분석 워커가 처리 중 5회 이상 실패한 메시지를 격리 보관 (14일간 보관)
# ------------------------------------------------------------------------------
import {
  to = aws_sqs_queue.analysis_dlq
  id = "https://sqs.ap-northeast-2.amazonaws.com/522448739569/healthassistant-analysis-dlq"
}

resource "aws_sqs_queue" "analysis_dlq" {
  name                       = "healthassistant-analysis-dlq"
  visibility_timeout_seconds = 30
  message_retention_seconds  = 1209600 # 14일 (분석 실패 원인 분석용 장기 보관)
  delay_seconds              = 0
  receive_wait_time_seconds  = 0
  sqs_managed_sse_enabled    = true

  lifecycle {
    ignore_changes = [max_message_size]
  }
}

# ------------------------------------------------------------------------------
# 2. 메인 분석 요청 큐 (Main Analysis Request Queue)
#    백엔드가 분석 요청을 적재하고, 분석 워커가 롱 폴링(20초)으로 수신 처리
# ------------------------------------------------------------------------------
import {
  to = aws_sqs_queue.analysis_requests
  id = "https://sqs.ap-northeast-2.amazonaws.com/522448739569/healthassistant-analysis-requests"
}

resource "aws_sqs_queue" "analysis_requests" {
  name                       = "healthassistant-analysis-requests"
  visibility_timeout_seconds = 300 # 5분 (워커의 AI 분석 처리를 위한 충분한 타임아웃)
  message_retention_seconds  = 345600 # 4일
  delay_seconds              = 0
  receive_wait_time_seconds  = 20 # 롱 폴링 (빈 요청 감소로 비용 절감)
  sqs_managed_sse_enabled    = true

  # 5회 처리 실패 시 DLQ로 메시지 격리
  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.analysis_dlq.arn
    maxReceiveCount     = 5
  })

  lifecycle {
    ignore_changes = [max_message_size]
  }
}
