$pptApp = New-Object -ComObject PowerPoint.Application
$pptApp.Visible = -1
$pres = $pptApp.Presentations.Add(-1)
$pres.PageSetup.SlideSize = 15 # ppSlideSizeOnScreen16x9 (960 x 540)
$slide = $pres.Slides.Add(1, 12) # ppLayoutBlank

# Helper function to convert RGB to BGR integer for COM
function RGB($r, $g, $b) {
    return [int]($r + ($g * 256) + ($b * 65536))
}

# Slide Background
$slide.FollowMasterBackground = 0
$slide.Background.Fill.Solid()
$slide.Background.Fill.ForeColor.RGB = RGB 15 23 42 # #0f172a

# 1. Top Header Area
# Badge & Category
$topBadge = $slide.Shapes.AddShape(1, 40, 24, 230, 22) # 1 = msoShapeRectangle
$topBadge.Fill.Solid()
$topBadge.Fill.ForeColor.RGB = RGB 30 41 59
$topBadge.Line.ForeColor.RGB = RGB 99 102 241
$topBadge.Line.Weight = 1
$topBadge.TextFrame.TextRange.Text = "인프라 아키텍처 및 자원 관리 | 정영석"
$topBadge.TextFrame.TextRange.Font.Size = 9
$topBadge.TextFrame.TextRange.Font.Name = "Malgun Gothic"
$topBadge.TextFrame.TextRange.Font.Color.RGB = RGB 165 180 252
$topBadge.TextFrame.MarginLeft = 5; $topBadge.TextFrame.MarginRight = 5; $topBadge.TextFrame.MarginTop = 2; $topBadge.TextFrame.MarginBottom = 2

# Main Title
$titleBox = $slide.Shapes.AddTextbox(1, 38, 48, 880, 36)
$titleBox.TextFrame.TextRange.Text = "테라폼(IaC) 관리 대상 자원 및 비관리 자원 분류"
$titleBox.TextFrame.TextRange.Font.Size = 20
$titleBox.TextFrame.TextRange.Font.Bold = -1
$titleBox.TextFrame.TextRange.Font.Name = "Malgun Gothic"
$titleBox.TextFrame.TextRange.Font.Color.RGB = RGB 248 250 252
$titleBox.TextFrame.MarginLeft = 0; $titleBox.TextFrame.MarginTop = 0

# Subtitle
$subBox = $slide.Shapes.AddTextbox(1, 38, 80, 880, 22)
$subBox.TextFrame.TextRange.Text = "운영 안정성 보장 및 도구(Terraform ↔ Ansible) 간 명확한 소유권 분리를 위한 관리 경계 수립"
$subBox.TextFrame.TextRange.Font.Size = 10
$subBox.TextFrame.TextRange.Font.Name = "Malgun Gothic"
$subBox.TextFrame.TextRange.Font.Color.RGB = RGB 148 163 184
$subBox.TextFrame.MarginLeft = 0; $subBox.TextFrame.MarginTop = 0

# 2. Left Column: Managed Resources
$leftBg = $slide.Shapes.AddShape(5, 40, 110, 425, 360) # 5 = msoShapeRoundedRectangle
$leftBg.Fill.Solid()
$leftBg.Fill.ForeColor.RGB = RGB 24 34 53
$leftBg.Line.ForeColor.RGB = RGB 16 185 129 # Emerald
$leftBg.Line.Weight = 1.5

# Left Header
$leftTitle = $slide.Shapes.AddTextbox(1, 55, 118, 250, 28)
$leftTitle.TextFrame.TextRange.Text = "● 테라폼 관리 대상 (Managed)"
$leftTitle.TextFrame.TextRange.Font.Size = 13
$leftTitle.TextFrame.TextRange.Font.Bold = -1
$leftTitle.TextFrame.TextRange.Font.Name = "Malgun Gothic"
$leftTitle.TextFrame.TextRange.Font.Color.RGB = RGB 52 211 153

$leftBadge = $slide.Shapes.AddShape(1, 330, 120, 120, 20)
$leftBadge.Fill.Solid()
$leftBadge.Fill.ForeColor.RGB = RGB 6 78 59
$leftBadge.Line.ForeColor.RGB = RGB 16 185 129
$leftBadge.TextFrame.TextRange.Text = "Import & 신규 생성"
$leftBadge.TextFrame.TextRange.Font.Size = 8.5
$leftBadge.TextFrame.TextRange.Font.Name = "Malgun Gothic"
$leftBadge.TextFrame.TextRange.Font.Color.RGB = RGB 167 243 208
$leftBadge.TextFrame.MarginTop = 2; $leftBadge.TextFrame.MarginBottom = 2

# Left Content Box
$leftText = $slide.Shapes.AddTextbox(1, 55, 150, 395, 270)
$tfL = $leftText.TextFrame
$tfL.WordWrap = -1
$tfL.MarginLeft = 0; $tfL.MarginRight = 0; $tfL.MarginTop = 0; $tfL.MarginBottom = 0

$leftItems = @(
    "1. 네트워크 계층 (VPC, 서브넷 5개, IGW, 라우팅 테이블)`n   [이유] 서비스 전체의 통신 기반으로, 기존 인프라 무중단 편입 완료 (Import)",
    "2. 컴퓨팅 계층 (ECS 클러스터, 태스크 정의, 서비스)`n   [이유] 서비스 런타임 컨테이너 사양 및 형상의 코드 기반 버전 관리",
    "3. 데이터 & 큐 (RDS PostgreSQL, SQS 큐 & DLQ)`n   [이유] 핵심 데이터 보존(prevent_destroy) 및 비동기 파이프라인 통제",
    "4. 보안 & 모니터링 인프라 (보안그룹, ECR, 모니터링 EC2)`n   [이유] 컨테이너 이미지 저장소 및 프로메테우스/그라파나 서버 호스팅",
    "5. 상태 관리 (S3 State 버킷, DynamoDB Lock 테이블)`n   [이유] 인프라 장부(tfstate) 암호화, 버전 관리 및 실행 충돌 방지"
)

$trL = $tfL.TextRange
$trL.Text = ($leftItems -join "`n`n")
$trL.Font.Size = 9.5
$trL.Font.Name = "Malgun Gothic"
$trL.Font.Color.RGB = RGB 226 232 240

# Highlight headers in left box
for ($i = 1; $i -le $trL.Paragraphs().Count; $i++) {
    $p = $trL.Paragraphs($i)
    if ($p.Text -match "^[1-5]\.") {
        $p.Font.Bold = -1
        $p.Font.Color.RGB = RGB 255 255 255
    } elseif ($p.Text -match "^\s*\[이유\]") {
        $p.Font.Color.RGB = RGB 148 163 184
    }
}

# Left Bottom Note
$leftFoot = $slide.Shapes.AddTextbox(1, 55, 438, 395, 25)
$leftFoot.TextFrame.TextRange.Text = "📌 효과: 자원 생성·변경·삭제를 코드로 단일화하여 형상 오염 원천 차단"
$leftFoot.TextFrame.TextRange.Font.Size = 8.5
$leftFoot.TextFrame.TextRange.Font.Name = "Malgun Gothic"
$leftFoot.TextFrame.TextRange.Font.Color.RGB = RGB 52 211 153

# 3. Right Column: Non-Managed Resources
$rightBg = $slide.Shapes.AddShape(5, 495, 110, 425, 360)
$rightBg.Fill.Solid()
$rightBg.Fill.ForeColor.RGB = RGB 24 34 53
$rightBg.Line.ForeColor.RGB = RGB 245 158 11 # Amber
$rightBg.Line.Weight = 1.5

# Right Header
$rightTitle = $slide.Shapes.AddTextbox(1, 510, 118, 250, 28)
$rightTitle.TextFrame.TextRange.Text = "■ 테라폼 비관리 대상 (Non-Managed)"
$rightTitle.TextFrame.TextRange.Font.Size = 13
$rightTitle.TextFrame.TextRange.Font.Bold = -1
$rightTitle.TextFrame.TextRange.Font.Name = "Malgun Gothic"
$rightTitle.TextFrame.TextRange.Font.Color.RGB = RGB 251 191 36

$rightBadge = $slide.Shapes.AddShape(1, 785, 120, 120, 20)
$rightBadge.Fill.Solid()
$rightBadge.Fill.ForeColor.RGB = RGB 120 53 15
$rightBadge.Line.ForeColor.RGB = RGB 245 158 11
$rightBadge.TextFrame.TextRange.Text = "외부 참조 & 도구 위임"
$rightBadge.TextFrame.TextRange.Font.Size = 8.5
$rightBadge.TextFrame.TextRange.Font.Name = "Malgun Gothic"
$rightBadge.TextFrame.TextRange.Font.Color.RGB = RGB 253 230 138
$rightBadge.TextFrame.MarginTop = 2; $rightBadge.TextFrame.MarginBottom = 2

# Right Content Box
$rightText = $slide.Shapes.AddTextbox(1, 510, 150, 395, 270)
$tfR = $rightText.TextFrame
$tfR.WordWrap = -1
$tfR.MarginLeft = 0; $tfR.MarginRight = 0; $tfR.MarginTop = 0; $tfR.MarginBottom = 0

$rightItems = @(
    "1. 도메인 & 인증 (Route53 Zone, Cognito User Pool)`n   [외부 참조 data] 회원 인증 데이터 및 최상위 DNS 유실 위험 원천 차단",
    "2. 관리자 웹 프론트엔드 (S3 Web, CloudFront)`n   [현행 유지] 3차 계획서 원칙 준수 (""관리자 웹 배포는 기존 경로 유지"")",
    "3. 모니터링 내부 소프트웨어 (Prometheus, Grafana 설정)`n   [Ansible 위임] 인프라(Terraform)와 OS/미들웨어 설정(Ansible) 역할 분리",
    "4. 기존 CloudFormation / CodePipeline 자원`n   [관리 제외] 배포 도구 간 자원 소유권 중복 충돌 방지",
    "5. 중지된 구 EC2 (2대) 및 과거 타겟 그룹`n   [관리 제외] 3차 아키텍처 미사용 레거시 자원으로 비용 절감 위해 정리"
)

$trR = $tfR.TextRange
$trR.Text = ($rightItems -join "`n`n")
$trR.Font.Size = 9.5
$trR.Font.Name = "Malgun Gothic"
$trR.Font.Color.RGB = RGB 226 232 240

for ($i = 1; $i -le $trR.Paragraphs().Count; $i++) {
    $p = $trR.Paragraphs($i)
    if ($p.Text -match "^[1-5]\.") {
        $p.Font.Bold = -1
        $p.Font.Color.RGB = RGB 255 255 255
    } elseif ($p.Text -match "^\s*\[") {
        $p.Font.Color.RGB = RGB 148 163 184
    }
}

# Right Bottom Note
$rightFoot = $slide.Shapes.AddTextbox(1, 510, 438, 395, 25)
$rightFoot.TextFrame.TextRange.Text = "📌 원칙: 유실 위험 자원은 참조로 보호, 소프트웨어는 Ansible에 위임"
$rightFoot.TextFrame.TextRange.Font.Size = 8.5
$rightFoot.TextFrame.TextRange.Font.Name = "Malgun Gothic"
$rightFoot.TextFrame.TextRange.Font.Color.RGB = RGB 251 191 36

# 4. Bottom Footer Banner
$footBanner = $slide.Shapes.AddShape(1, 40, 482, 880, 36)
$footBanner.Fill.Solid()
$footBanner.Fill.ForeColor.RGB = RGB 24 34 53
$footBanner.Line.ForeColor.RGB = RGB 51 65 85
$footBanner.Line.Weight = 1
$footBanner.TextFrame.TextRange.Text = "💡 핵심 결론: Terraform은 AWS 인프라 뼈대(VPC/ECS/RDS)를 불변 관리하고, Ansible은 모니터링 설정을 자동화하여 역할 분리 극대화"
$footBanner.TextFrame.TextRange.Font.Size = 10
$footBanner.TextFrame.TextRange.Font.Bold = -1
$footBanner.TextFrame.TextRange.Font.Name = "Malgun Gothic"
$footBanner.TextFrame.TextRange.Font.Color.RGB = RGB 226 232 240
$footBanner.TextFrame.MarginLeft = 15; $footBanner.TextFrame.MarginTop = 8

# Save Presentation
$outPath = "c:\Users\cas\.gemini\antigravity\scratch\healthassistant-infra\테라폼_자원관리분류_슬라이드.pptx"
$pres.SaveAs($outPath)
$pres.Close()
$pptApp.Quit()
[System.Runtime.InteropServices.Marshal]::ReleaseComObject($slide) | Out-Null
[System.Runtime.InteropServices.Marshal]::ReleaseComObject($pres) | Out-Null
[System.Runtime.InteropServices.Marshal]::ReleaseComObject($pptApp) | Out-Null
Write-Host "SUCCESS: $outPath created!"
