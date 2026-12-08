<#
.SYNOPSIS
  HealthAssistant Production Fail-Fast Verification Gate (L1 Infra + L2 HTTP/Security/Asset + L3 Monitoring/CI-CD)
.DESCRIPTION
  Verifies AWS infrastructure health, security boundaries, Grafana custom branding integrity,
  Prometheus scraping, CloudWatch alarms, and GitHub CI/CD pipeline connections.
  Exits with code 0 only if ALL gates PASS; exits with code 1 on any failure.
.EXAMPLE
  .\scripts\verify_prod.ps1
  .\scripts\verify_prod.ps1 -CheckTerraform
#>
param(
  [string]$Region = "ap-northeast-2",
  [string]$MonitoringIp = "13.209.115.168",
  [string]$GrafanaUser = $(if ($env:GRAFANA_USER) { $env:GRAFANA_USER } else { "admin" }),
  [string]$GrafanaPass = $env:GRAFANA_PASS,
  [switch]$CheckTerraform
)

$ErrorActionPreference = "Continue"
$script:Passed = 0
$script:Failed = 0
$script:Failures = @()

function Assert-Gate {
  param(
    [string]$Layer,
    [string]$Name,
    [bool]$Condition,
    [string]$Detail
  )
  if ($Condition) {
    $script:Passed++
    Write-Host ("[PASS] [{0}] {1} -- {2}" -f $Layer, $Name, $Detail) -ForegroundColor Green
  } else {
    $script:Failed++
    $msg = "[FAIL] [{0}] {1} -- {2}" -f $Layer, $Name, $Detail
    $script:Failures += $msg
    Write-Host $msg -ForegroundColor Red
  }
}

Write-Host "================================================================="
Write-Host " HealthAssistant Production Verification Gate (L1 / L2 / L3)"
Write-Host (" Timestamp (UTC): " + (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ"))
Write-Host "================================================================="

# ------------------------------------------------------------------
# L1: AWS INFRASTRUCTURE, SECURITY GOVERNANCE & CI/CD
# ------------------------------------------------------------------
$alb = aws elbv2 describe-load-balancers --names alb-healthassistant --region $Region --query "LoadBalancers[0]" --output json | ConvertFrom-Json
Assert-Gate "L1" "ALB Active" ($alb.State.Code -eq "active") ("DNS=" + $alb.DNSName)

$tgArn = aws elbv2 describe-target-groups --names tg-backend-ecs-8080 --region $Region --query "TargetGroups[0].TargetGroupArn" --output text
$tgHealth = aws elbv2 describe-target-health --target-group-arn $tgArn --region $Region --query "TargetHealthDescriptions[0].TargetHealth.State" --output text
Assert-Gate "L1" "ALB Target Healthy" ($tgHealth -eq "healthy") ("State=" + $tgHealth)

$ecsSvcs = aws ecs describe-services --cluster healthassistant-cluster --services healthassistant-backend-service healthassistant-analysis-worker-service --region $Region --query "services[].{Name:serviceName,Status:status,Desired:desiredCount,Running:runningCount}" --output json | ConvertFrom-Json
foreach ($s in $ecsSvcs) {
  Assert-Gate "L1" ("ECS " + $s.Name) ($s.Status -eq "ACTIVE" -and $s.Running -ge 1 -and $s.Running -eq $s.Desired) ("status=" + $s.Status + ", running=" + $s.Running + "/" + $s.Desired)
}

$rds = aws rds describe-db-instances --db-instance-identifier goormdb-private --region $Region --query "DBInstances[0].{Status:DBInstanceStatus,Public:PubliclyAccessible,Engine:EngineVersion}" --output json | ConvertFrom-Json
Assert-Gate "L1" "RDS Private & Available" ($rds.Status -eq "available" -and -not $rds.Public) ("status=" + $rds.Status + ", pg=" + $rds.Engine + ", public=" + $rds.Public)

$rdsSgRules = aws ec2 describe-security-groups --group-ids sg-0d922d5094c7658cb --region $Region --query "SecurityGroups[0].IpPermissions[0].UserIdGroupPairs[].GroupId" --output json | ConvertFrom-Json
Assert-Gate "L1" "RDS SG Locked to ECS Only" ($rdsSgRules.Count -eq 1 -and $rdsSgRules[0] -eq "sg-05d7cb01fc032bfab") ("allowed=" + ($rdsSgRules -join ","))

$eip = aws ec2 describe-addresses --public-ips $MonitoringIp --region $Region --query "Addresses[0].{Ip:PublicIp,Instance:InstanceId,Alloc:AllocationId}" --output json | ConvertFrom-Json
Assert-Gate "L1" "Monitoring Static EIP" ($eip.Ip -eq $MonitoringIp -and -not [string]::IsNullOrEmpty($eip.Instance)) ("ip=" + $eip.Ip + ", instance=" + $eip.Instance)

$cf = aws cloudfront get-distribution --id E2ZOH1DMBPO0KX --query "Distribution.{Status:Status,AlbOrigin:DistributionConfig.Origins.Items[0]}" --output json | ConvertFrom-Json
Assert-Gate "L1" "CloudFront E2E HTTPS Origin" ($cf.Status -eq "Deployed" -and $cf.AlbOrigin.DomainName -eq $alb.DNSName -and $cf.AlbOrigin.CustomOriginConfig.OriginProtocolPolicy -eq "https-only") ("status=" + $cf.Status + ", proto=" + $cf.AlbOrigin.CustomOriginConfig.OriginProtocolPolicy)

$kmsState = aws kms describe-key --key-id alias/cognito-audit-trail --region $Region --query "KeyMetadata.KeyState" --output text
Assert-Gate "L1" "KMS Cognito Audit Key" ($kmsState -eq "Enabled") ("state=" + $kmsState)

$cfgRec = aws configservice describe-configuration-recorder-status --region $Region --query "ConfigurationRecordersStatus[0].recording" --output text
Assert-Gate "L1" "AWS Config Recording" ($cfgRec -eq "True") ("recording=" + $cfgRec)

$r53Pol = aws iam list-attached-user-policies --user-name goorm-youngseok --query "AttachedPolicies[?PolicyName=='HealthAssistant-Route53-Protection-Policy'].PolicyName" --output text
Assert-Gate "L1" "Route53 Protection Policy Attached" ($r53Pol -eq "HealthAssistant-Route53-Protection-Policy") ("policy=" + $r53Pol)

$alarms = aws cloudwatch describe-alarms --alarm-names alb-backend-5xx-error-alarm alb-unhealthy-hosts-alarm alb-backend-response-time-high ecs-backend-cpu-high-alarm rds-high-connections-alarm --region $Region --query "MetricAlarms[].{Name:AlarmName,State:StateValue,Metric:MetricName}" --output json | ConvertFrom-Json
$badAlarms = $alarms | Where-Object { $_.State -ne "OK" }
Assert-Gate "L1" "Core CloudWatch Alarms OK" ($badAlarms.Count -eq 0 -and $alarms.Count -eq 5) ("total=" + $alarms.Count + ", non-OK=" + (($badAlarms | ForEach-Object { $_.Name + ":" + $_.State }) -join ","))

$conns = aws codeconnections list-connections --region $Region --query "Connections[].ConnectionStatus" --output json | ConvertFrom-Json
$badConns = $conns | Where-Object { $_ -ne "AVAILABLE" }
Assert-Gate "L1" "GitHub CodeConnections Available" ($conns.Count -ge 1 -and $badConns.Count -eq 0) ("available=" + $conns.Count)

if ($CheckTerraform) {
  $repoRoot = Split-Path -Parent $PSScriptRoot
  Push-Location $repoRoot
  terraform plan -lock=false -refresh=true -detailed-exitcode -no-color | Out-Null
  $tfExit = $LASTEXITCODE
  Pop-Location
  Assert-Gate "L1" "Terraform Drift Check" ($tfExit -eq 0) ("exitCode=" + $tfExit)
}

# ------------------------------------------------------------------
# L2: HTTP CONTRACT, SECURITY BOUNDARIES & ASSET/BRANDING INTEGRITY
# ------------------------------------------------------------------
$healthBody = & curl.exe -s --max-time 8 "https://api.healthassistant.cloud/actuator/health"
$healthCode = & curl.exe -s -o NUL -w "%{http_code}" --max-time 8 "https://api.healthassistant.cloud/actuator/health"
Assert-Gate "L2" "Backend /actuator/health" ($healthCode -eq "200" -and $healthBody -match '"status":"UP"') ("code=" + $healthCode + ", body=" + $healthBody)

$hcCode = & curl.exe -s -o NUL -w "%{http_code}" --max-time 8 "https://api.healthassistant.cloud/api/health-check"
Assert-Gate "L2" "Backend /api/health-check (CI/CD)" ($hcCode -eq "200") ("code=" + $hcCode)

foreach ($secTest in @(
  @{ Name = "Swagger UI Blocked"; Url = "https://api.healthassistant.cloud/swagger-ui/index.html"; Expect = "404"; Method = "GET" },
  @{ Name = "OpenAPI v3 Blocked"; Url = "https://api.healthassistant.cloud/v3/api-docs"; Expect = "404"; Method = "GET" },
  @{ Name = "Actuator Prometheus External Blocked"; Url = "https://api.healthassistant.cloud/actuator/prometheus"; Expect = "403"; Method = "GET" },
  @{ Name = "Actuator Root External Blocked"; Url = "https://api.healthassistant.cloud/actuator"; Expect = "403"; Method = "GET" },
  @{ Name = "TRACE Method Blocked"; Url = "https://api.healthassistant.cloud/actuator/health"; Expect = "405"; Method = "TRACE" },
  @{ Name = "CloudFront API Auth Gate"; Url = "https://www.healthassistant.cloud/api/notices?page=0&size=1"; Expect = "401"; Method = "GET" }
)) {
  $c = & curl.exe -s -X $secTest.Method -o NUL -w "%{http_code}" --max-time 8 $secTest.Url
  Assert-Gate "L2" $secTest.Name ($c -eq $secTest.Expect) ("code=" + $c + " (expected " + $secTest.Expect + ")")
}

$webHtml = & curl.exe -s --max-time 8 "https://www.healthassistant.cloud/"
$webCode = & curl.exe -s -o NUL -w "%{http_code}" --max-time 8 "https://www.healthassistant.cloud/"
Assert-Gate "L2" "Admin Web HTML Complete" ($webCode -eq "200" -and $webHtml -match '</html>' -and $webHtml -match '<div id="root">') ("code=" + $webCode)

$gfHtml = & curl.exe -s --max-time 8 ("http://{0}:3000/login" -f $MonitoringIp)
$gfCode = & curl.exe -s -o NUL -w "%{http_code}" --max-time 8 ("http://{0}:3000/login" -f $MonitoringIp)
Assert-Gate "L2" "Grafana /login Complete & Branded Title" ($gfCode -eq "200" -and $gfHtml -match '</html>' -and $gfHtml -match 'HealthAssistant 인프라 관제 센터' -and $gfHtml -match 'v=ha20261203') ("code=" + $gfCode + ", bytes=" + $gfHtml.Length)

$gfSvg = & curl.exe -s --max-time 8 ("http://{0}:3000/public/build/static/img/grafana_icon.8da070fb.svg?v=ha20261203" -f $MonitoringIp)
$gfSvgCode = & curl.exe -s -o NUL -w "%{http_code}" --max-time 8 ("http://{0}:3000/public/build/static/img/grafana_icon.8da070fb.svg?v=ha20261203" -f $MonitoringIp)
Assert-Gate "L2" "Grafana Custom Logo SVG Integrity" ($gfSvgCode -eq "200" -and $gfSvg -match 'viewBox="0 0 120 120"') ("code=" + $gfSvgCode + ", bytes=" + $gfSvg.Length)

# ------------------------------------------------------------------
# L3: MONITORING DATA PIPELINE (PROMETHEUS + GRAFANA DATASOURCES)
# ------------------------------------------------------------------
$prom = Invoke-RestMethod -Uri ("http://{0}:9090/api/v1/targets" -f $MonitoringIp) -TimeoutSec 8
$upTargets = @($prom.data.activeTargets | Where-Object { $_.health -eq "up" -and [string]::IsNullOrEmpty($_.lastError) })
Assert-Gate "L3" "Prometheus Targets 3/3 UP" ($upTargets.Count -eq 3 -and $prom.data.activeTargets.Count -eq 3) ("up=" + $upTargets.Count + "/" + $prom.data.activeTargets.Count)

$b64 = [Convert]::ToBase64String([System.Text.Encoding]::ASCII.GetBytes("${GrafanaUser}:${GrafanaPass}"))
$hdr = @{ Authorization = "Basic $b64" }
$gfDs = Invoke-RestMethod -Uri ("http://{0}:3000/api/datasources" -f $MonitoringIp) -Headers $hdr -TimeoutSec 8
foreach ($ds in $gfDs) {
  $dsH = Invoke-RestMethod -Uri ("http://{0}:3000/api/datasources/uid/{1}/health" -f $MonitoringIp, $ds.uid) -Headers $hdr -TimeoutSec 10
  Assert-Gate "L3" ("Grafana Datasource " + $ds.name) ($dsH.status -eq "OK") ("status=" + $dsH.status)
}

Write-Host "================================================================="
Write-Host (" SUMMARY: {0} PASSED, {1} FAILED" -f $script:Passed, $script:Failed)
Write-Host "================================================================="
if ($script:Failed -gt 0) {
  $script:Failures | ForEach-Object { Write-Host $_ -ForegroundColor Red }
  exit 1
}
exit 0
