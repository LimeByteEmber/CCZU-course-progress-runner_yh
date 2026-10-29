Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

function T {
    param(
        [Parameter(ValueFromRemainingArguments = $true)]
        [int[]]$Codes
    )

    return -join ($Codes | ForEach-Object { [char]$_ })
}

$uiTitle = T 0x8BFE 0x7A0B 0x8FDB 0x5EA6 0x81EA 0x52A8 0x63A8 0x8FDB 0x5DE5 0x5177
$textAccountLabel = T 0x8D26 0x53F7
$textPasswordLabel = T 0x5BC6 0x7801
$textStart = T 0x767B 0x5F55 0x5E76 0x5F00 0x59CB
$textPause = T 0x6682 0x505C
$textResume = T 0x7EE7 0x7EED
$textExit = T 0x9000 0x51FA
$textMode = T 0x6A21 0x5F0F
$textTargetProgress = T 0x76EE 0x6807 0x8FDB 0x5EA6
$textPreviewOnly = T 0x4EC5 0x9884 0x4E60
$textAfterclassOnly = T 0x4EC5 0x8BFE 0x540E 0x7EC3 0x4E60
$textBoth = T 0x9884 0x4E60 0x2B 0x8BFE 0x540E
$textUserPrefix = T 0x7528 0x6237 0xFF1A
$textRemainingPrefix = T 0x672A 0x5B8C 0x6210 0x8282 0x70B9 0xFF1A
$textCurrentPrefix = T 0x5F53 0x524D 0x8282 0x70B9 0xFF1A
$textNodeId = T 0x8282 0x70B9 0x49 0x44
$textNodeTitle = T 0x8282 0x70B9 0x540D 0x79F0
$textInitialScore = T 0x521D 0x59CB 0x5206
$textCurrentScore = T 0x5F53 0x524D 0x5206
$textStatus = T 0x72B6 0x6001
$textLogTitle = T 0x8FD0 0x884C 0x65E5 0x5FD7
$textIdle = T 0x72B6 0x6001 0xFF1A 0x7A7A 0x95F2
$textStarting = T 0x72B6 0x6001 0xFF1A 0x542F 0x52A8 0x4E2D
$textPausedPrefix = T 0x72B6 0x6001 0xFF1A 0x5DF2 0x6682 0x505C 0x20 0x7C 0x20 0x5DF2 0x8FD0 0x884C 0x20
$textRunningPrefix = T 0x72B6 0x6001 0xFF1A 0x8FD0 0x884C 0x4E2D 0x20 0x7C 0x20 0x5DF2 0x8FD0 0x884C 0x20
$textSecondsTarget = T 0x20 0x79D2 0x20 0x7C 0x20 0x76EE 0x6807 0x20
$textAttempted = T 0x20 0x7C 0x20 0x5DF2 0x5C1D 0x8BD5 0x20
$textErrorPrefix = T 0x72B6 0x6001 0xFF1A 0x9519 0x8BEF 0x20 0x7C 0x20
$textCompletedPrefix = T 0x72B6 0x6001 0xFF1A 0x5DF2 0x5B8C 0x6210 0x20 0x7C 0x20 0x76EE 0x6807 0x20
$textWorkerExit = T 0x540E 0x53F0 0x8FDB 0x7A0B 0x9000 0x51FA 0xFF0C 0x4EE3 0x7801 0xFF1A
$textNeedCredentials = T 0x8BF7 0x8F93 0x5165 0x8D26 0x53F7 0x548C 0x5BC6 0x7801 0x3002

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$projectRoot = Split-Path -Parent $scriptDir
. (Join-Path $scriptDir "PreviewRunner.Core.ps1")

$baseUrl = "http://47.117.117.212"
$courseId = 2
$answerBankPath = Join-Path $projectRoot "work\answer_bank.json"
$state = New-PreviewRunnerState
$script:workerProcess = $null
$script:snapshotPath = ""
$script:runLogPath = ""
$script:pauseFilePath = ""

$form = New-Object System.Windows.Forms.Form
$form.SuspendLayout()
$form.AutoScaleDimensions = New-Object System.Drawing.SizeF(96, 96)
$form.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::Dpi
$form.Text = $uiTitle
$form.ClientSize = New-Object System.Drawing.Size(960, 680)
$form.StartPosition = "CenterScreen"
$form.MinimumSize = New-Object System.Drawing.Size(900, 680)

$font = New-Object System.Drawing.Font("Microsoft YaHei UI", 9)
$form.Font = $font

$layout = New-Object System.Windows.Forms.TableLayoutPanel
$layout.Dock = "Fill"
$layout.Padding = New-Object System.Windows.Forms.Padding(16)
$layout.ColumnCount = 1
$layout.RowCount = 7
[void]$layout.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle("Percent", 100)))
foreach ($height in @(40, 36, 28)) {
    [void]$layout.RowStyles.Add((New-Object System.Windows.Forms.RowStyle("Absolute", $height)))
}
[void]$layout.RowStyles.Add((New-Object System.Windows.Forms.RowStyle("Percent", 40)))
[void]$layout.RowStyles.Add((New-Object System.Windows.Forms.RowStyle("Absolute", 28)))
[void]$layout.RowStyles.Add((New-Object System.Windows.Forms.RowStyle("Percent", 60)))
[void]$layout.RowStyles.Add((New-Object System.Windows.Forms.RowStyle("Absolute", 28)))

$loginLayout = New-Object System.Windows.Forms.TableLayoutPanel
$loginLayout.Dock = "Fill"
$loginLayout.Margin = New-Object System.Windows.Forms.Padding(0)
$loginLayout.ColumnCount = 7
$loginLayout.RowCount = 1
foreach ($column in @(@("AutoSize", 0), @("Percent", 45), @("AutoSize", 0), @("Percent", 55), @("Absolute", 118), @("Absolute", 76), @("Absolute", 76))) {
    [void]$loginLayout.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle($column[0], $column[1])))
}
[void]$loginLayout.RowStyles.Add((New-Object System.Windows.Forms.RowStyle("Percent", 100)))

$optionsLayout = New-Object System.Windows.Forms.TableLayoutPanel
$optionsLayout.Dock = "Fill"
$optionsLayout.Margin = New-Object System.Windows.Forms.Padding(0)
$optionsLayout.ColumnCount = 6
$optionsLayout.RowCount = 1
foreach ($column in @(@("Percent", 55), @("Percent", 45), @("AutoSize", 0), @("Absolute", 144), @("AutoSize", 0), @("Absolute", 88))) {
    [void]$optionsLayout.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle($column[0], $column[1])))
}
[void]$optionsLayout.RowStyles.Add((New-Object System.Windows.Forms.RowStyle("Percent", 100)))

$labelAccount = New-Object System.Windows.Forms.Label
$labelAccount.Location = New-Object System.Drawing.Point(20, 20)
$labelAccount.Size = New-Object System.Drawing.Size(50, 24)
$labelAccount.Text = $textAccountLabel

$textAccount = New-Object System.Windows.Forms.TextBox
$textAccount.Location = New-Object System.Drawing.Point(75, 18)
$textAccount.Size = New-Object System.Drawing.Size(190, 24)

$labelPassword = New-Object System.Windows.Forms.Label
$labelPassword.Location = New-Object System.Drawing.Point(280, 20)
$labelPassword.Size = New-Object System.Drawing.Size(50, 24)
$labelPassword.Text = $textPasswordLabel

$textPassword = New-Object System.Windows.Forms.TextBox
$textPassword.Location = New-Object System.Drawing.Point(335, 18)
$textPassword.Size = New-Object System.Drawing.Size(230, 24)
$textPassword.UseSystemPasswordChar = $true

$buttonStart = New-Object System.Windows.Forms.Button
$buttonStart.Location = New-Object System.Drawing.Point(610, 16)
$buttonStart.Size = New-Object System.Drawing.Size(100, 30)
$buttonStart.Text = $textStart
$buttonStart.Anchor = "Top, Right"

$buttonPause = New-Object System.Windows.Forms.Button
$buttonPause.Location = New-Object System.Drawing.Point(720, 16)
$buttonPause.Size = New-Object System.Drawing.Size(65, 30)
$buttonPause.Text = $textPause
$buttonPause.Enabled = $false
$buttonPause.Anchor = "Top, Right"

$buttonExit = New-Object System.Windows.Forms.Button
$buttonExit.Location = New-Object System.Drawing.Point(795, 16)
$buttonExit.Size = New-Object System.Drawing.Size(65, 30)
$buttonExit.Text = $textExit
$buttonExit.Anchor = "Top, Right"

$labelMode = New-Object System.Windows.Forms.Label
$labelMode.Location = New-Object System.Drawing.Point(570, 60)
$labelMode.Size = New-Object System.Drawing.Size(45, 24)
$labelMode.Text = $textMode
$labelMode.Anchor = "Top, Right"

$comboMode = New-Object System.Windows.Forms.ComboBox
$comboMode.Location = New-Object System.Drawing.Point(615, 56)
$comboMode.Size = New-Object System.Drawing.Size(110, 24)
$comboMode.DropDownStyle = "DropDownList"
[void]$comboMode.Items.Add($textPreviewOnly)
[void]$comboMode.Items.Add($textAfterclassOnly)
[void]$comboMode.Items.Add($textBoth)
$comboMode.SelectedIndex = 0
$comboMode.Anchor = "Top, Right"

$labelTargetProgress = New-Object System.Windows.Forms.Label
$labelTargetProgress.Location = New-Object System.Drawing.Point(735, 60)
$labelTargetProgress.Size = New-Object System.Drawing.Size(60, 24)
$labelTargetProgress.Text = $textTargetProgress
$labelTargetProgress.Anchor = "Top, Right"

$comboTargetPercent = New-Object System.Windows.Forms.ComboBox
$comboTargetPercent.Location = New-Object System.Drawing.Point(795, 56)
$comboTargetPercent.Size = New-Object System.Drawing.Size(65, 24)
$comboTargetPercent.DropDownStyle = "DropDownList"
foreach ($percent in 95..100) {
    [void]$comboTargetPercent.Items.Add(("{0}%" -f $percent))
}
$comboTargetPercent.SelectedIndex = 5
$comboTargetPercent.Anchor = "Top, Right"

$labelUser = New-Object System.Windows.Forms.Label
$labelUser.Location = New-Object System.Drawing.Point(20, 60)
$labelUser.Size = New-Object System.Drawing.Size(300, 24)
$labelUser.Text = $textUserPrefix + "-"

$labelRemaining = New-Object System.Windows.Forms.Label
$labelRemaining.Location = New-Object System.Drawing.Point(330, 60)
$labelRemaining.Size = New-Object System.Drawing.Size(230, 24)
$labelRemaining.Text = $textRemainingPrefix + "-"

$labelCurrent = New-Object System.Windows.Forms.Label
$labelCurrent.Location = New-Object System.Drawing.Point(20, 82)
$labelCurrent.Size = New-Object System.Drawing.Size(840, 24)
$labelCurrent.Text = $textCurrentPrefix + "-"
$labelCurrent.Anchor = "Top, Left, Right"

$gridTargets = New-Object System.Windows.Forms.DataGridView
$gridTargets.Location = New-Object System.Drawing.Point(20, 110)
$gridTargets.Size = New-Object System.Drawing.Size(840, 190)
$gridTargets.ReadOnly = $true
$gridTargets.AllowUserToAddRows = $false
$gridTargets.AllowUserToDeleteRows = $false
$gridTargets.AllowUserToResizeRows = $false
$gridTargets.RowHeadersVisible = $false
$gridTargets.SelectionMode = "FullRowSelect"
$gridTargets.AutoSizeColumnsMode = "Fill"
$gridTargets.Anchor = "Top, Left, Right"
$null = $gridTargets.Columns.Add("Id", $textNodeId)
$null = $gridTargets.Columns.Add("Title", $textNodeTitle)
$null = $gridTargets.Columns.Add("InitialScore", $textInitialScore)
$null = $gridTargets.Columns.Add("CurrentScore", $textCurrentScore)
$null = $gridTargets.Columns.Add("Status", $textStatus)

$labelLog = New-Object System.Windows.Forms.Label
$labelLog.Location = New-Object System.Drawing.Point(20, 315)
$labelLog.Size = New-Object System.Drawing.Size(160, 24)
$labelLog.Text = $textLogTitle

$textLog = New-Object System.Windows.Forms.TextBox
$textLog.Location = New-Object System.Drawing.Point(20, 345)
$textLog.Size = New-Object System.Drawing.Size(840, 255)
$textLog.Multiline = $true
$textLog.ReadOnly = $true
$textLog.ScrollBars = "Vertical"
$textLog.Font = New-Object System.Drawing.Font("Consolas", 9)
$textLog.Anchor = "Top, Bottom, Left, Right"

$labelStatus = New-Object System.Windows.Forms.Label
$labelStatus.Location = New-Object System.Drawing.Point(20, 615)
$labelStatus.Size = New-Object System.Drawing.Size(840, 24)
$labelStatus.Text = $textIdle
$labelStatus.Anchor = "Bottom, Left, Right"

foreach ($label in @($labelAccount, $labelPassword, $labelMode, $labelTargetProgress)) {
    $label.AutoSize = $true
    $label.Anchor = "Left"
    $label.Margin = New-Object System.Windows.Forms.Padding(3, 0, 8, 0)
}
$loginControls = @($labelAccount, $textAccount, $labelPassword, $textPassword, $buttonStart, $buttonPause, $buttonExit)
for ($column = 0; $column -lt $loginControls.Count; $column++) {
    $control = $loginControls[$column]
    if ($control -isnot [System.Windows.Forms.Label]) {
        $control.Dock = "Fill"
        $control.Margin = New-Object System.Windows.Forms.Padding(3, 5, 7, 5)
    }
    $loginLayout.Controls.Add($control, $column, 0)
}
$optionControls = @($labelUser, $labelRemaining, $labelMode, $comboMode, $labelTargetProgress, $comboTargetPercent)
for ($column = 0; $column -lt $optionControls.Count; $column++) {
    $control = $optionControls[$column]
    if ($control -is [System.Windows.Forms.ComboBox]) {
        $control.Anchor = "Left, Right"
        $control.Margin = New-Object System.Windows.Forms.Padding(3, 5, 7, 5)
    } elseif ($control -eq $labelUser -or $control -eq $labelRemaining) {
        $control.Dock = "Fill"
        $control.TextAlign = "MiddleLeft"
        $control.AutoEllipsis = $true
    }
    $optionsLayout.Controls.Add($control, $column, 0)
}
$mainControls = @($loginLayout, $optionsLayout, $labelCurrent, $gridTargets, $labelLog, $textLog, $labelStatus)
for ($row = 0; $row -lt $mainControls.Count; $row++) {
    $control = $mainControls[$row]
    $control.Dock = "Fill"
    $control.Margin = New-Object System.Windows.Forms.Padding(3)
    if ($control -is [System.Windows.Forms.Label]) {
        $control.TextAlign = "MiddleLeft"
        $control.AutoEllipsis = $true
    }
    $layout.Controls.Add($control, 0, $row)
}
$gridTargets.ColumnHeadersHeightSizeMode = "AutoSize"
$form.Controls.Add($layout)
$form.ResumeLayout($true)
$form.PerformLayout()

function Read-PreviewRunnerTextFileWithRetry {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [switch]$Raw,

        [int]$MaxRetries = 5
    )

    for ($attempt = 1; $attempt -le $MaxRetries; $attempt++) {
        try {
            if ($Raw) {
                return Get-Content -LiteralPath $Path -Raw -Encoding UTF8 -ErrorAction Stop
            }
            return @(Get-Content -LiteralPath $Path -Encoding UTF8 -ErrorAction Stop)
        } catch {
            if ($attempt -eq $MaxRetries) {
                return $null
            }
            Start-Sleep -Milliseconds (60 * $attempt)
        }
    }

    return $null
}

function Stop-PreviewRunnerWorkerTree {
    if (-not $script:workerProcess) {
        return
    }

    try {
        $script:workerProcess.Refresh()
        if ($script:workerProcess.HasExited) {
            return
        }

        $pending = New-Object System.Collections.Queue
        $pending.Enqueue([int]$script:workerProcess.Id)
        $processIds = New-Object System.Collections.Generic.List[int]

        while ($pending.Count -gt 0) {
            $parentId = [int]$pending.Dequeue()
            [void]$processIds.Add($parentId)
            $children = @(Get-WmiObject Win32_Process -Filter ("ParentProcessId={0}" -f $parentId) -ErrorAction SilentlyContinue)
            foreach ($child in $children) {
                $pending.Enqueue([int]$child.ProcessId)
            }
        }

        $ids = @($processIds.ToArray())
        [array]::Reverse($ids)
        foreach ($id in $ids) {
            try {
                $proc = Get-Process -Id $id -ErrorAction Stop
                Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
            } catch {
            }
        }
    } finally {
        if (-not [string]::IsNullOrWhiteSpace($script:pauseFilePath)) {
            Remove-Item -LiteralPath $script:pauseFilePath -Force -ErrorAction SilentlyContinue
        }
        $script:workerProcess = $null
    }
}

function ConvertTo-PreviewRunnerCommandLineArgument {
    param([string]$Value)

    if ($null -eq $Value) {
        return '""'
    }

    $escaped = $Value.Replace('"', '\"')
    return '"' + $escaped + '"'
}

function Convert-PreviewRunnerStatusText {
    param([string]$Status)

    switch ($Status) {
        "Pending" { return (T 0x5F85 0x5904 0x7406) }
        "Running" { return (T 0x8FD0 0x884C 0x4E2D) }
        "CoursePageVerified100" { return (T 0x8BFE 0x7A0B 0x9875 0x8FBE 0x6807) }
        "AfterclassSubmitted" { return (T 0x8BFE 0x540E 0x5DF2 0x63D0 0x4EA4) }
        "AfterclassNoQuestions" { return (T 0x8BFE 0x540E 0x65E0 0x9898) }
        "BothAfterclassFailed" { return (T 0x8BFE 0x540E 0x5931 0x8D25) }
        "NoPscGrowth" { return (T 0x5206 0x6570 0x65E0 0x589E 0x957F) }
        "PageNot100" { return (T 0x672A 0x8FBE 0x6807) }
        "Graph100PageNot100" { return (T 0x56FE 0x8C31 0x31 0x30 0x30 0x25 0xFF0C 0x8BFE 0x7A0B 0x9875 0x672A 0x8FBE 0x6807) }
        "VerifyMissing" { return (T 0x9A8C 0x8BC1 0x7F3A 0x5931) }
        "NodeFailed" { return (T 0x8282 0x70B9 0x5931 0x8D25) }
        default {
            if ([string]::IsNullOrWhiteSpace($Status)) {
                return "-"
            }
            return $Status
        }
    }
}

$refreshUi = {
    if (-not [string]::IsNullOrWhiteSpace($script:snapshotPath) -and (Test-Path -LiteralPath $script:snapshotPath)) {
        try {
            $snapshotText = Read-PreviewRunnerTextFileWithRetry -Path $script:snapshotPath -Raw
            if ([string]::IsNullOrWhiteSpace($snapshotText)) {
                throw "Snapshot is temporarily unavailable."
            }
            $snapshot = $snapshotText | ConvertFrom-Json -ErrorAction Stop
            $state.UserDisplayName = [string]$snapshot.userDisplayName
            $state.RemainingCount = [int]$snapshot.remainingCount
            $state.CurrentNodeTitle = [string]$snapshot.currentNodeTitle
            $state.TotalSelected = [int]$snapshot.totalSelected
            $state.IsRunning = [bool]$snapshot.isRunning
            $state.IsCompleted = [bool]$snapshot.isCompleted
            $state.HasError = [bool]$snapshot.hasError
            $state.ErrorMessage = [string]$snapshot.errorMessage
            $state.IsPaused = if ($snapshot.PSObject.Properties.Name -contains "isPaused") { [bool]$snapshot.isPaused } else { $false }
            if ($snapshot.startedAt) {
                $state.StartedAt = [datetime]$snapshot.startedAt
            }
            $state.Targets.Clear()
            foreach ($target in @($snapshot.targets)) {
                [void]$state.Targets.Add([pscustomobject]@{
                    id = [int]$target.id
                    title = [string]$target.title
                    initialScore = [double]$target.initialScore
                    currentScore = [double]$target.currentScore
                    status = [string]$target.status
                })
            }
        } catch {
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($script:runLogPath) -and (Test-Path -LiteralPath $script:runLogPath)) {
        try {
            $logLines = Read-PreviewRunnerTextFileWithRetry -Path $script:runLogPath
            if ($null -eq $logLines) {
                throw "Log is temporarily unavailable."
            }
            $state.Logs.Clear()
            foreach ($line in @($logLines)) {
                [void]$state.Logs.Add($line)
            }
        } catch {
        }
    }

    if ($script:workerProcess -and $script:workerProcess.HasExited -and $buttonStart.Enabled -eq $false) {
        $textAccount.Enabled = $true
        $textPassword.Enabled = $true
        $comboMode.Enabled = $true
        $comboTargetPercent.Enabled = $true
        $buttonStart.Enabled = $true
        $buttonPause.Enabled = $false
        $buttonPause.Text = $textPause
        if (-not [string]::IsNullOrWhiteSpace($script:pauseFilePath)) {
            Remove-Item -LiteralPath $script:pauseFilePath -Force -ErrorAction SilentlyContinue
        }
        if ($script:workerProcess.ExitCode -ne 0 -and -not $state.HasError) {
            $state.HasError = $true
            $state.ErrorMessage = $textWorkerExit + $script:workerProcess.ExitCode
            Add-PreviewRunnerLog -State $state -Message $state.ErrorMessage
        }
    }

    $labelUser.Text = $textUserPrefix + ($(if ([string]::IsNullOrWhiteSpace($state.UserDisplayName)) { "-" } else { $state.UserDisplayName }))
    $labelRemaining.Text = $textRemainingPrefix + $(if ($state.RemainingCount -ge 0) { $state.RemainingCount } else { "-" })
    $labelCurrent.Text = $textCurrentPrefix + $(if ([string]::IsNullOrWhiteSpace($state.CurrentNodeTitle)) { "-" } else { $state.CurrentNodeTitle })

    $gridTargets.Rows.Clear()
    foreach ($target in @($state.Targets)) {
        [void]$gridTargets.Rows.Add(
            [string]$target.id,
            [string]$target.title,
            [string]$target.initialScore,
            [string]$target.currentScore,
            (Convert-PreviewRunnerStatusText -Status ([string]$target.status))
        )
    }

    $joinedLogs = [string]::Join([Environment]::NewLine, @($state.Logs))
    if ($textLog.Text -ne $joinedLogs) {
        $textLog.Text = $joinedLogs
        $textLog.SelectionStart = $textLog.TextLength
        $textLog.ScrollToCaret()
    }

    if ($state.IsRunning) {
        $elapsed = if ($state.StartedAt) { [int]((Get-Date) - [datetime]$state.StartedAt).TotalSeconds } else { 0 }
        if ($state.IsPaused -or ((-not [string]::IsNullOrWhiteSpace($script:pauseFilePath)) -and (Test-Path -LiteralPath $script:pauseFilePath))) {
            $labelStatus.Text = $textPausedPrefix + $elapsed + $textSecondsTarget + $state.TotalSelected + $textAttempted + $state.Targets.Count
            $buttonPause.Text = $textResume
        } else {
            $labelStatus.Text = $textRunningPrefix + $elapsed + $textSecondsTarget + $state.TotalSelected + $textAttempted + $state.Targets.Count
            $buttonPause.Text = $textPause
        }
    } elseif ($state.HasError) {
        $labelStatus.Text = $textErrorPrefix + $state.ErrorMessage
    } elseif ($state.IsCompleted) {
        $labelStatus.Text = $textCompletedPrefix + $state.TotalSelected + $textAttempted + $state.Targets.Count
    } else {
        $labelStatus.Text = $textIdle
    }
}

$uiTimer = New-Object System.Windows.Forms.Timer
$uiTimer.Interval = 1000
$uiTimer.Add_Tick($refreshUi)
$uiTimer.Start()

$progressTimer = New-Object System.Windows.Forms.Timer
$progressTimer.Interval = 30000
$progressTimer.Add_Tick({
    if ($script:workerProcess -and -not $script:workerProcess.HasExited) {
        Add-PreviewRunnerLog -State $state -Message ("UI 30s progress: remaining={0}; current={1}" -f $state.RemainingCount, $(if ([string]::IsNullOrWhiteSpace($state.CurrentNodeTitle)) { "-" } else { $state.CurrentNodeTitle }))
    }
})
$progressTimer.Start()

$buttonStart.Add_Click({
    if ($script:workerProcess -and -not $script:workerProcess.HasExited) {
        return
    }
    if ([string]::IsNullOrWhiteSpace($textAccount.Text) -or [string]::IsNullOrWhiteSpace($textPassword.Text)) {
        [System.Windows.Forms.MessageBox]::Show($textNeedCredentials, $uiTitle, [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning) | Out-Null
        return
    }

    $textAccount.Enabled = $false
    $textPassword.Enabled = $false
    $comboMode.Enabled = $false
    $comboTargetPercent.Enabled = $false
    $buttonStart.Enabled = $false
    $buttonPause.Enabled = $true
    $buttonPause.Text = $textPause
    $labelStatus.Text = $textStarting
    Add-PreviewRunnerLog -State $state -Message "Start button clicked"

    $runId = Get-Date -Format "yyyyMMdd-HHmmss"
    $runDir = Join-Path $scriptDir ("runner_state\" + $runId)
    New-Item -ItemType Directory -Path $runDir -Force | Out-Null
    $script:snapshotPath = Join-Path $runDir "snapshot.json"
    $script:runLogPath = Join-Path $runDir "runner.log"
    $script:pauseFilePath = Join-Path $runDir "pause.flag"
    Remove-Item -LiteralPath $script:pauseFilePath -Force -ErrorAction SilentlyContinue
    $state.SnapshotPath = ""
    $state.LogFilePath = ""
    $state.PauseFilePath = $script:pauseFilePath
    $state.Logs.Clear()
    Add-PreviewRunnerLog -State $state -Message "Start button clicked"

    try {
        $progressMode = switch ($comboMode.SelectedIndex) {
            1 { "AfterclassOnly" }
            2 { "Both" }
            default { "PreviewOnly" }
        }
        $targetPercent = 95 + [int]$comboTargetPercent.SelectedIndex
        $workerScript = Join-Path $scriptDir "preview_runner_worker.ps1"
        $args = @(
            "-NoProfile",
            "-ExecutionPolicy", "Bypass",
            "-File", $workerScript,
            "-LoginAccount", $textAccount.Text.Trim(),
            "-Password", $textPassword.Text,
            "-BaseUrl", $baseUrl,
            "-CourseId", [string]$courseId,
            "-TargetCount", "9999",
            "-CandidateLimit", "9999",
            "-MaxMasteryCyclesPerNode", "30",
            "-NoGrowthSkipCycles", "5",
            "-AnswerBankPath", $answerBankPath,
            "-SnapshotPath", $script:snapshotPath,
            "-LogFilePath", $script:runLogPath,
            "-PauseFilePath", $script:pauseFilePath,
            "-ProgressMode", $progressMode,
            "-TargetPercent", [string]$targetPercent
        )
        $argumentLine = ($args | ForEach-Object { ConvertTo-PreviewRunnerCommandLineArgument -Value ([string]$_) }) -join " "
        $script:workerProcess = Start-Process -FilePath "powershell.exe" -ArgumentList $argumentLine -WindowStyle Hidden -PassThru
        Add-PreviewRunnerLog -State $state -Message ("Worker started: pid={0}" -f $script:workerProcess.Id)
    } catch {
        $state.HasError = $true
        $state.ErrorMessage = $_.Exception.Message
        Add-PreviewRunnerLog -State $state -Message ("Worker start failed: {0}" -f $_.Exception.Message)
        $textAccount.Enabled = $true
        $textPassword.Enabled = $true
        $comboMode.Enabled = $true
        $comboTargetPercent.Enabled = $true
        $buttonStart.Enabled = $true
        $buttonPause.Enabled = $false
        $buttonPause.Text = $textPause
    }
})

$buttonPause.Add_Click({
    if (-not $script:workerProcess -or $script:workerProcess.HasExited -or [string]::IsNullOrWhiteSpace($script:pauseFilePath)) {
        return
    }

    if (Test-Path -LiteralPath $script:pauseFilePath) {
        Remove-Item -LiteralPath $script:pauseFilePath -Force -ErrorAction SilentlyContinue
        $state.IsPaused = $false
        $buttonPause.Text = $textPause
        Add-PreviewRunnerLog -State $state -Message "Resume button clicked"
    } else {
        Set-Content -LiteralPath $script:pauseFilePath -Value ("paused at {0}" -f (Get-Date -Format "s")) -Encoding UTF8
        $state.IsPaused = $true
        $buttonPause.Text = $textResume
        Add-PreviewRunnerLog -State $state -Message "Pause button clicked"
    }
})

$buttonExit.Add_Click({
    Add-PreviewRunnerLog -State $state -Message "Exit button clicked"
    Stop-PreviewRunnerWorkerTree
    $form.Close()
})

$form.Add_FormClosing({
    Stop-PreviewRunnerWorkerTree
})

$form.Add_Shown({
    $workingArea = [System.Windows.Forms.Screen]::FromControl($form).WorkingArea
    $dpiScale = $form.CurrentAutoScaleDimensions.Width / 96.0
    $form.MinimumSize = New-Object System.Drawing.Size(
        [Math]::Min([int](900 * $dpiScale), $workingArea.Width),
        [Math]::Min([int](680 * $dpiScale), $workingArea.Height)
    )
    if ($form.Width -gt $workingArea.Width -or $form.Height -gt $workingArea.Height) {
        $form.WindowState = [System.Windows.Forms.FormWindowState]::Maximized
    }
    $textAccount.Focus()
})

[void]$form.ShowDialog()
