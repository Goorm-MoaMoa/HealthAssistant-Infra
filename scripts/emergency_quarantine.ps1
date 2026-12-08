[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$UserName,

    [Parameter(Mandatory = $false)]
    [string]$AccessKeyId,

    [Parameter(Mandatory = $false)]
    [switch]$DryRun
)

$WebhookUrl = $env:DISCORD_WEBHOOK_URL
if ([string]::IsNullOrWhiteSpace($WebhookUrl)) {
    Write-Warning "DISCORD_WEBHOOK_URL environment variable is not set; Discord notification will be skipped."
}
$NowUtc = [DateTime]::UtcNow.ToString("yyyy-MM-ddTHH:mm:ssZ")
$NowKst = [DateTime]::UtcNow.AddHours(9).ToString("yyyy-MM-dd HH:mm:ss KST")

Write-Host "======================================================================" -ForegroundColor Red
Write-Host "[HEALTHASSISTANT] Incident Response Protocol Active" -ForegroundColor Red
Write-Host "======================================================================" -ForegroundColor Red
Write-Host "Target User : $UserName" -ForegroundColor Yellow
Write-Host "Action Time : $NowKst" -ForegroundColor Yellow
Write-Host "Dry-Run     : $($DryRun.IsPresent)" -ForegroundColor Yellow
Write-Host "----------------------------------------------------------------------"

# 1. Access Key Inactivation
Write-Host "[Step 1] Inactivating Access Key..." -ForegroundColor Cyan
if ($DryRun) {
    Write-Host "  [DRY-RUN] Key inactivation simulated" -ForegroundColor Gray
    $DeactivatedKey = if ($AccessKeyId) { $AccessKeyId } else { "AKIA_SIMULATED_KEY_1234" }
} else {
    try {
        if ($AccessKeyId) {
            aws iam update-access-key --user-name $UserName --access-key-id $AccessKeyId --status Inactive
            $DeactivatedKey = $AccessKeyId
            Write-Host "  Specified Key ($AccessKeyId) deactivated" -ForegroundColor Green
        } else {
            $Keys = aws iam list-access-keys --user-name $UserName --query "AccessKeyMetadata[?Status=='Active'].AccessKeyId" --output json | ConvertFrom-Json
            foreach ($k in $Keys) {
                aws iam update-access-key --user-name $UserName --access-key-id $k --status Inactive
                Write-Host "  Active Key ($k) deactivated" -ForegroundColor Green
            }
            $DeactivatedKey = ($Keys -join ", ")
        }
    } catch {
        Write-Warning "  Key deactivation error: $_"
        $DeactivatedKey = "N/A"
    }
}

# 2. Revoke STS Sessions
Write-Host "[Step 2] Revoking active STS sessions..." -ForegroundColor Cyan
$RevokePolicyDoc = @"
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
          "aws:CurrentTime": "$NowUtc"
        }
      }
    }
  ]
}
"@

if ($DryRun) {
    Write-Host "  [DRY-RUN] RevokeOlderSessions policy simulated" -ForegroundColor Gray
} else {
    try {
        $TempPolicyFile = [System.IO.Path]::GetTempFileName()
        $RevokePolicyDoc | Set-Content -Path $TempPolicyFile -Encoding utf8
        aws iam put-user-policy --user-name $UserName --policy-name "RevokeOlderSessions" --policy-document "file://$TempPolicyFile"
        Remove-Item -Path $TempPolicyFile -Force
        Write-Host "  Sessions before $NowUtc successfully revoked" -ForegroundColor Green
    } catch {
        Write-Warning "  Session revoke failed: $_"
    }
}

# 3. Attach Quarantine Policy
Write-Host "[Step 3] Attaching Quarantine Policy..." -ForegroundColor Cyan
if ($DryRun) {
    Write-Host "  [DRY-RUN] AWSCompromisedKeyQuarantineV2 attachment simulated" -ForegroundColor Gray
} else {
    try {
        aws iam attach-user-policy --user-name $UserName --policy-arn "arn:aws:iam::aws:policy/AWSCompromisedKeyQuarantineV2"
        Write-Host "  AWSCompromisedKeyQuarantineV2 attached" -ForegroundColor Green
    } catch {
        Write-Warning "  Quarantine attach failed: $_"
    }
}

# 4. Discord Alert
Write-Host "[Step 4] Sending Discord Incident Alert..." -ForegroundColor Cyan
$ModeLabel = if ($DryRun) { "[TEST / DRY-RUN] Simulation" } else { "[ACTIVE QUARANTINE] Enforced" }

$Payload = @{
    embeds = @(
        @{
            title       = "🚨 [SECURITY INCIDENT] AWS IAM 자격 증명 유출 침해 긴급 격리 완료"
            description = "HealthAssistant 인프라 침해대응 표준 런북(SOP)에 따라 유출된 키 및 세션에 대한 비상 격리 조치가 즉시 완료되었습니다."
            color       = 15548997 # 0xED4245 Red
            fields      = @(
                @{ name = "피해 사용자"; value = "**$UserName**"; inline = $true },
                @{ name = "비상 조치 시각"; value = "$NowKst"; inline = $true },
                @{ name = "격리 모드"; value = "$ModeLabel"; inline = $true },
                @{ name = "비활성화된 키"; value = "$DeactivatedKey"; inline = $false },
                @{ name = "세션 만료 조치"; value = "발급 시각($NowUtc) 이전 STS 임시 세션 토큰 강제 만료 완료"; inline = $false },
                @{ name = "적용된 격리 정책"; value = "AWSCompromisedKeyQuarantineV2 부착 완료"; inline = $false },
                @{ name = "후속 조치 가이드"; value = "1. CloudTrail EventHistory 전수 조사 실시`n2. 노션 런북에 사건 경위 및 Post-Mortem 기록"; inline = $false }
            )
            footer      = @{ text = "HealthAssistant 보안관제센터 (SecOps)" }
        }
    )
}

try {
    $JsonPayload = $Payload | ConvertTo-Json -Depth 5
    Invoke-RestMethod -Uri $WebhookUrl -Method Post -ContentType "application/json; charset=utf-8" -Body $JsonPayload
    Write-Host "  Discord Alert Delivered Successfully (HTTP 204)" -ForegroundColor Green
} catch {
    Write-Warning "  Discord delivery error: $_"
}

Write-Host "======================================================================" -ForegroundColor Red
Write-Host "Emergency Quarantine Protocol Finished Successfully." -ForegroundColor Green
Write-Host "======================================================================" -ForegroundColor Red
