<#
.SYNOPSIS
PowerShell runner for standalone skill repository fnt-subscription-recurring-billing.
#>
[CmdletBinding()]
param(
    [ValidateSet('Info', 'Checklist', 'Template', 'Validate', 'InstallLocal')]
    [string]$Mode = 'Info',
    [string]$Path = '',
    [string]$TargetDir = '.agents/skills/fnt-subscription-recurring-billing'
)

$ErrorActionPreference = 'Stop'
$SkillId = '419'
$SkillSlug = 'fnt-subscription-recurring-billing'
$RepoUrl = 'https://github.com/vbc-official/fnt-subscription-recurring-billing.git'

$RequiredInputs = @(
    @{ Field = 'Danh mục gói cước (Plans & Pricing)'; Detail = 'Mã gói, chu kỳ (MONTHLY, YEARLY), giá VND, giới hạn tính năng (quotas) và số ngày dùng thử (trial_days).' },
    @{ Field = 'Phương thức thu tiền hỗ trợ'; Detail = 'Chuyển khoản VietQR định kỳ (Manual Invoice + QR) và/hoặc Thẻ quốc tế / Ví điện tử có lưu Token (Recurring Token).' },
    @{ Field = 'Chính sách Grace Period & Dunning'; Detail = 'Số ngày ân hạn sau khi đến hạn chưa thanh toán (ví dụ 3-7 ngày) và lịch nhắc nợ (-7d, -3d, 0d, +3d).' },
    @{ Field = 'Quy tắc nâng/hạ gói'; Detail = 'Nâng gói áp dụng ngay (tính bù trừ tiền), hạ gói áp dụng vào đầu chu kỳ tiếp theo.' }
)
$Checklist = @(
    'Database schema cho `plans`, `subscriptions`, `subscription_invoices` với unique cycle constraint.',
    'SubscriptionService hỗ trợ subscribe, upgrade (có proration), downgrade (cuối kỳ) và cancel.',
    'Billing Cron Job sinh hóa đơn định kỳ và thực thi lịch nhắc nợ Dunning (Email/ZNS).',
    'Middleware kiểm tra trạng thái Subscription (ACTIVE / PAST_DUE / SUSPENDED) trên API ứng dụng.'
)

switch ($Mode) {
    'Info' {
        [PSCustomObject]@{
            Id = $SkillId
            Slug = $SkillSlug
            Title = 'Thiết kế hệ thống thu phí định kỳ (SaaS Subscription), gia hạn và nhắc nợ'
            Category = 'Tích hợp Web/App & Fintech Việt Nam'
            RequiredInputs = $RequiredInputs.Count
            ChecklistItems = $Checklist.Count
            CloneCommand = "git clone $RepoUrl $TargetDir"
        } | Format-List
    }
    'Checklist' {
        for ($i = 0; $i -lt $Checklist.Count; $i++) {
            Write-Output ("{0}. [ ] {1}" -f ($i + 1), $Checklist[$i])
        }
    }
    'Template' {
        $outPath = if ($Path) { $Path } else { "$SkillSlug-input.json" }
        $tpl = [ordered]@{}
        foreach ($item in $RequiredInputs) { $tpl[$item.Field] = '' }
        $tpl | ConvertTo-Json -Depth 4 | Set-Content -Path $outPath -Encoding UTF8
        Write-Output "Created template at $outPath"
    }
    'Validate' {
        if (-not $Path -or -not (Test-Path $Path)) { throw "Provide an existing JSON file via -Path." }
        $payload = Get-Content -Path $Path -Raw -Encoding UTF8 | ConvertFrom-Json
        $missing = @()
        $present = @()
        foreach ($item in $RequiredInputs) {
            $f = $item.Field
            $val = $payload.$f
            if ($null -eq $val -or [string]::IsNullOrWhiteSpace([string]$val)) { $missing += $f } else { $present += $f }
        }
        [PSCustomObject]@{ Skill = $SkillSlug; Ready = ($missing.Count -eq 0); Present = $present; Missing = $missing } | ConvertTo-Json -Depth 4
        if ($missing.Count -gt 0) { exit 2 }
    }
    'InstallLocal' {
        git clone $RepoUrl $TargetDir
    }
}
