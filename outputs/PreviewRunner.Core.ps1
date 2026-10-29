Set-StrictMode -Version Latest

function New-PreviewRunnerState {
    $logs = [System.Collections.ArrayList]::Synchronized((New-Object System.Collections.ArrayList))
    $targets = [System.Collections.ArrayList]::Synchronized((New-Object System.Collections.ArrayList))
    return [hashtable]::Synchronized(@{
        StartedAt = $null
        IsRunning = $false
        IsCompleted = $false
        HasError = $false
        ErrorMessage = ""
        UserDisplayName = ""
        RemainingCount = 0
        Token = ""
        Logs = $logs
        Targets = $targets
        LogFilePath = ""
        SnapshotPath = ""
        PauseFilePath = ""
        CurrentNodeId = $null
        CurrentNodeTitle = ""
        CourseId = 2
        TotalSelected = 0
    })
}

function Add-PreviewRunnerLog {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$State,

        [Parameter(Mandatory = $true)]
        [string]$Message
    )

    $line = "[{0}] {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Message
    [void]$State.Logs.Add($line)
    if ($State.ContainsKey("LogFilePath") -and -not [string]::IsNullOrWhiteSpace($State.LogFilePath)) {
        for ($attempt = 1; $attempt -le 5; $attempt++) {
            try {
                Add-Content -LiteralPath $State.LogFilePath -Value $line -Encoding UTF8
                break
            } catch {
                if ($attempt -eq 5) {
                    break
                }
                Start-Sleep -Milliseconds (80 * $attempt)
            }
        }
    }
    if ($State.ContainsKey("SnapshotPath") -and -not [string]::IsNullOrWhiteSpace($State.SnapshotPath)) {
        Save-PreviewRunnerSnapshot -State $State
    }
}

function Save-PreviewRunnerSnapshot {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$State
    )

    if (-not $State.ContainsKey("SnapshotPath") -or [string]::IsNullOrWhiteSpace($State.SnapshotPath)) {
        return
    }

    $snapshot = [pscustomobject]@{
        startedAt = if ($State.StartedAt) { ([datetime]$State.StartedAt).ToString("s") } else { $null }
        isRunning = [bool]$State.IsRunning
        isCompleted = [bool]$State.IsCompleted
        hasError = [bool]$State.HasError
        errorMessage = [string]$State.ErrorMessage
        userDisplayName = [string]$State.UserDisplayName
        remainingCount = [int]$State.RemainingCount
        currentNodeTitle = [string]$State.CurrentNodeTitle
        totalSelected = [int]$State.TotalSelected
        isPaused = if ($State.ContainsKey("PauseFilePath")) { Test-PreviewRunnerPaused -PauseFilePath $State.PauseFilePath } else { $false }
        targets = @($State.Targets | ForEach-Object {
            [pscustomobject]@{
                id = [int]$_.id
                title = [string]$_.title
                initialScore = [double]$_.initialScore
                currentScore = [double]$_.currentScore
                status = [string]$_.status
            }
        })
    }

    $json = $snapshot | ConvertTo-Json -Depth 6
    $targetPath = $State.SnapshotPath
    $targetDir = Split-Path -Parent $targetPath
    if (-not [string]::IsNullOrWhiteSpace($targetDir) -and -not (Test-Path -LiteralPath $targetDir)) {
        New-Item -ItemType Directory -Path $targetDir | Out-Null
    }

    for ($attempt = 1; $attempt -le 10; $attempt++) {
        $tempPath = Join-Path $targetDir ("{0}.{1}.tmp" -f ([System.IO.Path]::GetFileName($targetPath)), ([guid]::NewGuid()))
        $backupPath = Join-Path $targetDir ("{0}.{1}.bak" -f ([System.IO.Path]::GetFileName($targetPath)), ([guid]::NewGuid()))
        try {
            Set-Content -LiteralPath $tempPath -Value $json -Encoding UTF8
            if (Test-Path -LiteralPath $targetPath) {
                [System.IO.File]::Replace($tempPath, $targetPath, $backupPath)
                Remove-Item -LiteralPath $backupPath -Force -ErrorAction SilentlyContinue
            } else {
                Move-Item -LiteralPath $tempPath -Destination $targetPath -Force
            }
            return
        } catch {
            Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $backupPath -Force -ErrorAction SilentlyContinue
            if ($attempt -eq 10) {
                throw
            }
            Start-Sleep -Milliseconds (80 * $attempt)
        }
    }
}

function Test-PreviewRunnerPaused {
    param(
        [string]$PauseFilePath
    )

    return (-not [string]::IsNullOrWhiteSpace($PauseFilePath)) -and (Test-Path -LiteralPath $PauseFilePath)
}

function Wait-PreviewRunnerIfPaused {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$State
    )

    if (-not $State.ContainsKey("PauseFilePath") -or [string]::IsNullOrWhiteSpace($State.PauseFilePath)) {
        return
    }

    $loggedPause = $false
    while (Test-PreviewRunnerPaused -PauseFilePath $State.PauseFilePath) {
        if (-not $loggedPause) {
            Add-PreviewRunnerLog -State $State -Message "Paused by user."
            $loggedPause = $true
        }
        Start-Sleep -Seconds 1
    }
    if ($loggedPause) {
        Add-PreviewRunnerLog -State $State -Message "Resumed by user."
    }
}

function Invoke-PreviewRunnerApi {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Uri,

        [ValidateSet("Get", "Post")]
        [string]$Method = "Get",

        [hashtable]$Headers,

        [object]$Body,

        [int]$TimeoutSec = 60,

        [int]$MaxRetries = 3
    )

    for ($attempt = 1; $attempt -le $MaxRetries; $attempt++) {
        try {
            $params = @{
                Uri = $Uri
                Method = $Method
                TimeoutSec = $TimeoutSec
            }
            if ($Headers) {
                $params.Headers = $Headers
            }
            if ($PSBoundParameters.ContainsKey("Body")) {
                $params.ContentType = "application/json"
                $params.Body = $Body | ConvertTo-Json -Compress -Depth 10
            }
            return Invoke-RestMethod @params
        } catch {
            if ($attempt -eq $MaxRetries) {
                $detail = $_.Exception.Message
                if ($_.Exception.Response) {
                    try {
                        $stream = $_.Exception.Response.GetResponseStream()
                        if ($stream -and $stream.CanRead) {
                            $reader = New-Object System.IO.StreamReader($stream)
                            $responseText = $reader.ReadToEnd()
                            if (-not [string]::IsNullOrWhiteSpace($responseText)) {
                                $detail = "$detail | $responseText"
                            }
                        }
                    } catch {
                    }
                }
                throw $detail
            }
            Start-Sleep -Seconds ([Math]::Min(2 * $attempt, 6))
        }
    }
}

function Login-PreviewRunner {
    param(
        [Parameter(Mandatory = $true)]
        [string]$BaseUrl,

        [Parameter(Mandatory = $true)]
        [string]$LoginAccount,

        [Parameter(Mandatory = $true)]
        [string]$Password
    )

    $resp = Invoke-PreviewRunnerApi -Uri "$BaseUrl/api/auth/login" -Method Post -Body @{
        loginAccount = $LoginAccount
        password = $Password
    }

    return [pscustomobject]@{
        Token = [string]$resp.token
        ExpiresAt = [string]$resp.expiresAt
        UserId = [int]$resp.user.id
        DisplayName = [string]$resp.user.displayName
        UserType = [int]$resp.user.userType
        MustChangePassword = [bool]$resp.mustChangePassword
    }
}

function Get-PreviewRunnerHeaders {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Token
    )

    return @{
        Authorization = "Bearer $Token"
        Accept = "application/json, text/plain, */*"
    }
}

function ConvertTo-FlatCourseNodes {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Graph
    )

    $rows = New-Object System.Collections.Generic.List[object]

    function Add-Items {
        param([object[]]$Items)

        foreach ($item in $Items) {
            if ($null -eq $item) {
                continue
            }
            if ($item.PSObject.Properties.Name -contains "previewScore") {
                $rows.Add([pscustomobject]@{
                    id = [int]$item.id
                    title = [string]$item.title
                    previewScore = if ($null -eq $item.previewScore) { $null } else { [double]$item.previewScore }
                    currentScore = if ($null -eq $item.currentScore) { $null } else { [double]$item.currentScore }
                    reinforcementScore = if ($null -eq $item.reinforcementScore) { $null } else { [double]$item.reinforcementScore }
                    canBindQuiz = [bool]$item.canBindQuiz
                }) | Out-Null
            }
            if (($item.PSObject.Properties.Name -contains "children") -and $item.children) {
                Add-Items -Items @($item.children)
            }
        }
    }

    if ($Graph -is [array]) {
        Add-Items -Items $Graph
    } elseif ($Graph.nodes) {
        Add-Items -Items @($Graph.nodes)
    } else {
        Add-Items -Items @($Graph)
    }

    return @($rows.ToArray())
}

function Get-CourseGraphNodes {
    param(
        [Parameter(Mandatory = $true)]
        [string]$BaseUrl,

        [Parameter(Mandatory = $true)]
        [string]$Token,

        [int]$CourseId = 2
    )

    $graph = Invoke-PreviewRunnerApi -Uri "$BaseUrl/api/courses/$CourseId/graph" -Headers (Get-PreviewRunnerHeaders -Token $Token) -Method Get
    return ConvertTo-FlatCourseNodes -Graph $graph
}

function ConvertTo-CourseGraphRelatedNodes {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Subgraph
    )

    $related = New-Object System.Collections.Generic.List[object]
    $seen = @{}
    foreach ($groupName in @("incomingFromUpper", "outgoingToUpper")) {
        if (-not $Subgraph.parentContext -or -not ($Subgraph.parentContext.PSObject.Properties.Name -contains $groupName)) {
            continue
        }

        foreach ($item in @($Subgraph.parentContext.$groupName)) {
            if ($null -eq $item -or $null -eq $item.nodeId) {
                continue
            }
            $nodeId = [int]$item.nodeId
            if ($seen.ContainsKey($nodeId)) {
                continue
            }

            $seen[$nodeId] = $true
            $relation = if ($groupName -eq "incomingFromUpper") { "incoming" } else { "outgoing" }
            $related.Add([pscustomobject]@{
                id = $nodeId
                title = [string]$item.title
                relation = $relation
            }) | Out-Null
        }
    }

    return @($related.ToArray())
}

function Get-CourseGraphRelatedNodes {
    param(
        [Parameter(Mandatory = $true)]
        [string]$BaseUrl,

        [Parameter(Mandatory = $true)]
        [string]$Token,

        [Parameter(Mandatory = $true)]
        [int]$NodeId,

        [int]$CourseId = 2
    )

    $subgraph = Invoke-PreviewRunnerApi -Uri "$BaseUrl/api/courses/$CourseId/graph/nodes/$NodeId/subgraph" -Headers (Get-PreviewRunnerHeaders -Token $Token) -Method Get
    return ConvertTo-CourseGraphRelatedNodes -Subgraph $subgraph
}

function ConvertTo-MasteryNodes {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Mastery
    )

    return @($Mastery.nodes | ForEach-Object {
        $psc = if ($null -eq $_.psc) { 0.0 } else { [double]$_.psc }
        [pscustomobject]@{
            id = [int]$_.nodeId
            title = [string]$_.title
            psc = $psc
            displayPercent = [int][Math]::Round($psc * 100)
            canBindQuiz = $true
        }
    })
}

function Get-CourseMasteryNodes {
    param(
        [Parameter(Mandatory = $true)]
        [string]$BaseUrl,

        [Parameter(Mandatory = $true)]
        [string]$Token,

        [int]$CourseId = 2
    )

    $mastery = Invoke-PreviewRunnerApi -Uri "$BaseUrl/api/student/courses/$CourseId/mastery/me" -Headers (Get-PreviewRunnerHeaders -Token $Token) -Method Get
    return ConvertTo-MasteryNodes -Mastery $mastery
}

function Get-GraphNodeScore {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Node
    )

    $scores = New-Object System.Collections.Generic.List[double]
    foreach ($fieldName in @("previewScore", "currentScore", "reinforcementScore")) {
        if (($Node.PSObject.Properties.Name -contains $fieldName) -and $null -ne $Node.$fieldName) {
            [void]$scores.Add([double]$Node.$fieldName)
        }
    }

    if ($scores.Count -eq 0) {
        return 0.0
    }
    return [double](($scores | Measure-Object -Minimum).Minimum)
}

function Get-NodeProgressScore {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Node
    )

    if ($Node.PSObject.Properties.Name -contains "psc") {
        return [double]$Node.displayPercent
    }
    return Get-GraphNodeScore -Node $Node
}

function Select-LowestPreviewNodes {
    param(
        [Parameter(Mandatory = $true)]
        [object[]]$Nodes,

        [int]$Count = 2,

        [double]$TargetPscThreshold = 0.995
    )

    return ,@(
        $Nodes |
        Where-Object { $_.canBindQuiz -and -not (Test-NodeServerComplete -Node $_ -TargetPscThreshold $TargetPscThreshold) } |
        Sort-Object @{ Expression = { Get-NodeProgressScore -Node $_ } }, id |
        Select-Object -First $Count
    )
}

function Select-LowestGraphIncompletePreviewNodes {
    param(
        [Parameter(Mandatory = $true)]
        [object[]]$PageNodes,

        [Parameter(Mandatory = $true)]
        [object[]]$GraphNodes,

        [int]$Count = 2,

        [double]$TargetPscThreshold = 0.995
    )

    $graphById = @{}
    foreach ($graphNode in @($GraphNodes)) {
        if ($null -ne $graphNode -and $null -ne $graphNode.id) {
            $graphById[[int]$graphNode.id] = $graphNode
        }
    }

    return ,@(
        $PageNodes |
        Where-Object {
            $_.canBindQuiz -and
            -not (Test-NodeServerComplete -Node $_ -TargetPscThreshold $TargetPscThreshold) -and
            $graphById.ContainsKey([int]$_.id) -and
            -not (Test-NodeServerComplete -Node $graphById[[int]$_.id])
        } |
        Sort-Object @{ Expression = { Get-NodeProgressScore -Node $_ } }, id |
        Select-Object -First $Count
    )
}

function Select-SequentialAfterclassNodes {
    param(
        [Parameter(Mandatory = $true)]
        [object[]]$Nodes,

        [int]$Count = 5
    )

    return ,@(
        $Nodes |
        Where-Object { $_.canBindQuiz } |
        Select-Object -First $Count
    )
}

function Select-RotatedAfterclassNodes {
    param(
        [Parameter(Mandatory = $true)]
        [object[]]$Nodes,

        [int]$Count = 5,

        [object]$StartIndex = $null
    )

    $bindable = @($Nodes | Where-Object { $_.canBindQuiz })
    if ($bindable.Count -eq 0 -or $Count -le 0) {
        return ,@()
    }

    $start = if ($null -ne $StartIndex) {
        [Math]::Abs([int]$StartIndex) % $bindable.Count
    } else {
        Get-Random -Minimum 0 -Maximum $bindable.Count
    }

    $selected = New-Object System.Collections.Generic.List[object]
    for ($i = 0; $i -lt $Count; $i++) {
        $index = ($start + $i) % $bindable.Count
        [void]$selected.Add($bindable[$index])
    }

    return ,@($selected.ToArray())
}

function Load-AnswerBank {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        return @{}
    }

    $raw = Get-Content -LiteralPath $Path -Raw
    if ([string]::IsNullOrWhiteSpace($raw)) {
        return @{}
    }

    $json = $raw | ConvertFrom-Json
    $map = @{}
    foreach ($prop in $json.PSObject.Properties) {
        $map[$prop.Name] = $prop.Value
    }
    return $map
}

function Save-AnswerBank {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [hashtable]$Bank
    )

    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir | Out-Null
    }
    $Bank | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $Path -Encoding UTF8
}

function Update-AnswerBankEntry {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [string]$QuestionKey,

        [Parameter(Mandatory = $true)]
        [object]$Answer
    )

    $mutex = New-Object System.Threading.Mutex($false, "Global\PreviewRunnerAnswerBank")
    try {
        [void]$mutex.WaitOne()
        $bank = Load-AnswerBank -Path $Path
        $bank[$QuestionKey] = $Answer
        Save-AnswerBank -Path $Path -Bank $bank
        return $bank
    } finally {
        try {
            [void]$mutex.ReleaseMutex()
        } catch {
        }
        $mutex.Dispose()
    }
}

function Get-DefaultAnswer {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Question
    )

    if ($Question.options -and $Question.options.Count -gt 0) {
        return $Question.options[0].key
    }
    if ([int]$Question.questionType -eq 4) {
        return "T"
    }
    return ""
}

function Get-IntentionalWrongAnswer {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Question,

        [object]$KnownCorrectAnswer = $null
    )

    $knownCorrect = @()
    if ($null -ne $KnownCorrectAnswer) {
        $convertedCorrect = ConvertTo-AnswerStringList -Answer $KnownCorrectAnswer
        $knownCorrect = @(
            foreach ($item in @($convertedCorrect)) {
                if ($item -is [System.Collections.IEnumerable] -and $item -isnot [string]) {
                    foreach ($nestedItem in @($item)) {
                        [string]$nestedItem
                    }
                } else {
                    [string]$item
                }
            }
        )
    }

    $optionKeys = @()
    if (($Question.PSObject.Properties.Name -contains "options") -and $Question.options -and $Question.options.Count -gt 0) {
        $optionKeys = @(
            $Question.options |
            ForEach-Object { [string]$_.key } |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
        )
    }

    if ($optionKeys.Count -gt 0) {
        if ($knownCorrect.Count -gt 0) {
            foreach ($key in $optionKeys) {
                if ($knownCorrect -notcontains $key) {
                    return $key
                }
            }
        }

        if ([int]$Question.questionType -eq 4) {
            if ($optionKeys -contains "F") {
                return "F"
            }
            if ($optionKeys -contains "T") {
                return "T"
            }
        }

        return [string]$optionKeys[($optionKeys.Count - 1)]
    }

    if ([int]$Question.questionType -eq 4) {
        if ($knownCorrect -contains "T") {
            return "F"
        }
        return "F"
    }

    return "__preview_runner_wrong_answer__"
}

function ConvertTo-AnswerStringList {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Answer
    )

    if ($Answer -is [string]) {
        return ,@(
            $Answer -split "," |
            ForEach-Object { $_.Trim() } |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
        )
    }

    if ($Answer -is [System.Collections.IEnumerable]) {
        return ,@(
            @($Answer) |
            ForEach-Object { [string]$_ } |
            ForEach-Object { $_.Trim() } |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
        )
    }

    return ,@([string]$Answer)
}

function New-SubmitBody {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Question,

        [Parameter(Mandatory = $true)]
        [object]$Answer
    )

    if ([int]$Question.questionType -eq 2) {
        $answerList = ConvertTo-AnswerStringList -Answer $Answer
        return @{
            questionId = [int]$Question.questionId
            answerList = $answerList
        }
    }

    return @{
        questionId = [int]$Question.questionId
        answerText = [string]$Answer
    }
}

function New-LearningSubmitBody {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Question,

        [Parameter(Mandatory = $true)]
        [object]$Answer,

        [bool]$EndSessionAfterAnswer = $false
    )

    if ([int]$Question.questionType -eq 2) {
        $answerText = if ($Answer -is [System.Collections.IEnumerable] -and $Answer -isnot [string]) { (@($Answer) -join ",") } else { [string]$Answer }
    } else {
        $answerText = [string]$Answer
    }

    return @{
        answer = @{
            questionId = [string]$Question.questionId
            answerText = $answerText
            answerList = @()
        }
        endSessionAfterAnswer = $EndSessionAfterAnswer
    }
}

function Get-CorrectLearningAnswer {
    param(
        [Parameter(Mandatory = $true)]
        [object]$SubmitResponse
    )

    if ($SubmitResponse.correctAnswer -and $SubmitResponse.correctAnswer.answerList -and $SubmitResponse.correctAnswer.answerList.Count -gt 0) {
        return @($SubmitResponse.correctAnswer.answerList)
    }
    if ($SubmitResponse.correctAnswer -and $null -ne $SubmitResponse.correctAnswer.answerText) {
        return [string]$SubmitResponse.correctAnswer.answerText
    }
    return $null
}

function Invoke-AfterclassNodePractice {
    param(
        [Parameter(Mandatory = $true)]
        [string]$BaseUrl,

        [Parameter(Mandatory = $true)]
        [string]$Token,

        [Parameter(Mandatory = $true)]
        [int]$NodeId,

        [Parameter(Mandatory = $true)]
        [string]$NodeTitle,

        [Parameter(Mandatory = $true)]
        [string]$AnswerBankPath,

        [Parameter(Mandatory = $true)]
        [hashtable]$State,

        [int]$QuestionCount = 5
    )

    $headers = Get-PreviewRunnerHeaders -Token $Token
    $headers["Content-Type"] = "application/json"
    $answerBank = Load-AnswerBank -Path $AnswerBankPath

    Wait-PreviewRunnerIfPaused -State $State
    $adaptive = Invoke-PreviewRunnerApi -Uri "$BaseUrl/api/student/afterclass/$NodeId/adaptive?count=$QuestionCount" -Method Get -Headers $headers
    if (-not $adaptive.questions -or $adaptive.questions.Count -eq 0) {
        Add-PreviewRunnerLog -State $State -Message ("Afterclass skipped, no questions: {0}" -f $NodeTitle)
        return $null
    }

    $answers = @()
    foreach ($question in @($adaptive.questions)) {
        $questionKey = [string]$question.questionId
        $answer = if ($answerBank.ContainsKey($questionKey)) { $answerBank[$questionKey] } else { Get-DefaultAnswer -Question $question }
        $answers += New-SubmitBody -Question $question -Answer $answer
    }

    $submit = Invoke-PreviewRunnerApi -Uri "$BaseUrl/api/student/afterclass/$NodeId/submit" -Method Post -Headers $headers -Body @{ answers = $answers }
    Add-PreviewRunnerLog -State $State -Message ("Afterclass submitted: {0} -> {1}/{2} rate={3}" -f $NodeTitle, $submit.earnedScore, $submit.maxScore, $submit.scoreRate)

    $needsRetry = $false
    foreach ($item in @($submit.items)) {
        $questionKey = [string]$item.questionId
        if ($item.correctAnswers -and $item.correctAnswers.Count -gt 0) {
            $correctAnswer = if ($item.correctAnswers.Count -gt 1) { @($item.correctAnswers) } else { [string]$item.correctAnswers[0] }
            $answerBank = Update-AnswerBankEntry -Path $AnswerBankPath -QuestionKey $questionKey -Answer $correctAnswer
            if (-not $item.isCorrect) {
                $needsRetry = $true
            }
        }
    }

    if ($needsRetry) {
        $retryAnswers = @()
        foreach ($question in @($adaptive.questions)) {
            $questionKey = [string]$question.questionId
            $answer = if ($answerBank.ContainsKey($questionKey)) { $answerBank[$questionKey] } else { Get-DefaultAnswer -Question $question }
            $retryAnswers += New-SubmitBody -Question $question -Answer $answer
        }
        $submit = Invoke-PreviewRunnerApi -Uri "$BaseUrl/api/student/afterclass/$NodeId/submit" -Method Post -Headers $headers -Body @{ answers = $retryAnswers }
        Add-PreviewRunnerLog -State $State -Message ("Afterclass resubmitted with cached answers: {0} -> {1}/{2} rate={3}" -f $NodeTitle, $submit.earnedScore, $submit.maxScore, $submit.scoreRate)
    }

    return $submit
}

function Get-CourseNodeById {
    param(
        [Parameter(Mandatory = $true)]
        [object[]]$Nodes,

        [Parameter(Mandatory = $true)]
        [int]$NodeId
    )

    return @($Nodes | Where-Object { [int]$_.id -eq $NodeId })[0]
}

function Get-NodeScoreSummary {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Node
    )

    if ($Node.PSObject.Properties.Name -contains "psc") {
        return "psc={0}; display={1}%" -f $Node.psc, $Node.displayPercent
    }
    return "preview={0}; current={1}; reinforcement={2}" -f $Node.previewScore, $Node.currentScore, $Node.reinforcementScore
}

function Get-TargetPscThreshold {
    param(
        [ValidateRange(95, 100)]
        [int]$TargetPercent = 100
    )

    if ($TargetPercent -ge 100) {
        return 0.995
    }
    return [double]$TargetPercent / 100.0
}

function Test-NodeServerComplete {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Node,

        [double]$TargetPscThreshold = 0.995
    )

    if ($null -eq $Node) {
        return $false
    }
    if ($Node.PSObject.Properties.Name -contains "psc") {
        return [double]$Node.psc -ge $TargetPscThreshold
    }
    if (-not ($Node.PSObject.Properties.Name -contains "previewScore") -or $null -eq $Node.previewScore -or [double]$Node.previewScore -lt 100) {
        return $false
    }
    if (($Node.PSObject.Properties.Name -contains "currentScore") -and $null -ne $Node.currentScore -and [double]$Node.currentScore -lt 100) {
        return $false
    }
    if (($Node.PSObject.Properties.Name -contains "reinforcementScore") -and $null -ne $Node.reinforcementScore -and [double]$Node.reinforcementScore -lt 100) {
        return $false
    }
    return $true
}

function Test-ShouldForceWorkspaceCycle {
    param(
        [object]$PageNode,
        [object]$GraphNode,
        [double]$TargetPscThreshold = 0.995
    )

    return (-not (Test-NodeServerComplete -Node $PageNode -TargetPscThreshold $TargetPscThreshold)) -and (Test-NodeServerComplete -Node $GraphNode)
}

function Test-ShouldRunCoursePageRecovery {
    param(
        [object]$PageNode,
        [double]$TargetPscThreshold = 0.995
    )

    return -not (Test-NodeServerComplete -Node $PageNode -TargetPscThreshold $TargetPscThreshold)
}

function Get-CoursePageRecoverySteps {
    param(
        [ValidateSet("PreviewOnly", "AfterclassOnly", "Both")]
        [string]$ProgressMode = "PreviewOnly"
    )

    if ($ProgressMode -eq "PreviewOnly") {
        return "workspace"
    }
    if ($ProgressMode -eq "AfterclassOnly") {
        return "afterclass"
    }
    return @("workspace", "afterclass")
}

function Get-PreviewRecoveryQuestionLimit {
    return 40
}

function Test-ShouldRunPreviewStep {
    param(
        [ValidateSet("PreviewOnly", "AfterclassOnly", "Both")]
        [string]$ProgressMode = "PreviewOnly"
    )

    return $ProgressMode -ne "AfterclassOnly"
}

function Get-BothModePreviewPassCount {
    return 5
}

function Test-ShouldStopPreviewQuestionLoop {
    param(
        [Parameter(Mandatory = $true)]
        [double]$MasteryScore,

        [switch]$ForceWorkspaceCycle,

        [double]$TargetMasteryScore = 100.0
    )

    if ($ForceWorkspaceCycle -and $TargetMasteryScore -ge 100.0) {
        return $false
    }

    return $MasteryScore -ge $TargetMasteryScore
}

function Test-GraphNodeReachedTarget {
    param(
        [object]$Node,

        [double]$TargetMasteryScore = 100.0
    )

    if ($null -eq $Node) {
        return $false
    }
    return (Get-GraphNodeScore -Node $Node) -ge $TargetMasteryScore
}

function Invoke-LearningNodeProgression {
    param(
        [Parameter(Mandatory = $true)]
        [string]$BaseUrl,

        [Parameter(Mandatory = $true)]
        [string]$Token,

        [Parameter(Mandatory = $true)]
        [int]$NodeId,

        [Parameter(Mandatory = $true)]
        [string]$NodeTitle,

        [Parameter(Mandatory = $true)]
        [string]$AnswerBankPath,

        [Parameter(Mandatory = $true)]
        [hashtable]$State,

        [int]$MaxQuestionsPerSession = 10,

        [int]$MaxSessions = 12,

        [int]$CourseId = 2
    )

    $headers = Get-PreviewRunnerHeaders -Token $Token
    $headers["Content-Type"] = "application/json"
    $answerBank = Load-AnswerBank -Path $AnswerBankPath

    for ($sessionNo = 1; $sessionNo -le $MaxSessions; $sessionNo++) {
        Wait-PreviewRunnerIfPaused -State $State
        $beforeNode = Get-CourseNodeById -Nodes (Get-CourseMasteryNodes -BaseUrl $BaseUrl -Token $Token -CourseId $CourseId) -NodeId $NodeId
        if ($null -eq $beforeNode) {
            throw "Node $NodeId was not found in the mastery endpoint."
        }
        if (Test-NodeServerComplete -Node $beforeNode) {
            Add-PreviewRunnerLog -State $State -Message ("Node already complete in course mastery: {0} ({1})" -f $NodeTitle, (Get-NodeScoreSummary -Node $beforeNode))
            return $beforeNode
        }

        Add-PreviewRunnerLog -State $State -Message ("Learning session {0} start: {1} ({2})" -f $sessionNo, $NodeTitle, (Get-NodeScoreSummary -Node $beforeNode))
        $modePath = if ($sessionNo % 2 -eq 1) { "preview-sessions" } else { "reinforcement-sessions" }
        $session = Invoke-PreviewRunnerApi -Uri "$BaseUrl/api/student/knowledge-nodes/$NodeId/$modePath/start" -Method Post -Headers $headers
        $sessionId = [int]$session.sessionId
        $question = $session.currentQuestion

        for ($i = 0; $i -lt $MaxQuestionsPerSession; $i++) {
            Wait-PreviewRunnerIfPaused -State $State
            if (-not $question) {
                break
            }

            $questionKey = [string]$question.questionId
            $answer = if ($answerBank.ContainsKey($questionKey)) { $answerBank[$questionKey] } else { Get-DefaultAnswer -Question $question }
            $submit = Invoke-PreviewRunnerApi -Uri "$BaseUrl/api/student/knowledge-learning-sessions/$sessionId/questions/submit" -Method Post -Headers $headers -Body (New-LearningSubmitBody -Question $question -Answer $answer)

            if (-not $submit.isCorrect) {
                $correctAnswer = Get-CorrectLearningAnswer -SubmitResponse $submit
                if ($null -ne $correctAnswer) {
                    $answerBank = Update-AnswerBankEntry -Path $AnswerBankPath -QuestionKey $questionKey -Answer $correctAnswer
                }
                Add-PreviewRunnerLog -State $State -Message ("Learning answer wrong, cached correct answer: {0} Q{1}" -f $NodeTitle, $question.questionId)
            } else {
                $answerBank = Update-AnswerBankEntry -Path $AnswerBankPath -QuestionKey $questionKey -Answer $answer
                Add-PreviewRunnerLog -State $State -Message ("Learning answer accepted: {0} Q{1} -> ability {2}" -f $NodeTitle, $question.questionId, $submit.currentAbilityScore)
            }

            if ($submit.isCompleted) {
                break
            }
            $question = $submit.nextQuestion
        }

        $afterNode = Get-CourseNodeById -Nodes (Get-CourseMasteryNodes -BaseUrl $BaseUrl -Token $Token -CourseId $CourseId) -NodeId $NodeId
        Add-PreviewRunnerLog -State $State -Message ("Learning session {0} end: {1} -> {2}" -f $sessionNo, $NodeTitle, (Get-NodeScoreSummary -Node $afterNode))
        if (Test-NodeServerComplete -Node $afterNode) {
            return $afterNode
        }
    }

    return Get-CourseNodeById -Nodes (Get-CourseMasteryNodes -BaseUrl $BaseUrl -Token $Token -CourseId $CourseId) -NodeId $NodeId
}

function Invoke-PreviewNodeProgression {
    param(
        [Parameter(Mandatory = $true)]
        [string]$BaseUrl,

        [Parameter(Mandatory = $true)]
        [string]$Token,

        [Parameter(Mandatory = $true)]
        [int]$NodeId,

        [Parameter(Mandatory = $true)]
        [string]$NodeTitle,

        [Parameter(Mandatory = $true)]
        [string]$AnswerBankPath,

        [Parameter(Mandatory = $true)]
        [hashtable]$State,

        [int]$MaxQuestionsPerPass = 12,

        [int]$MaxPasses = 12,

        [int]$CourseId = 2,

        [switch]$ForceWorkspaceCycle,

        [double]$TargetMasteryScore = 100.0
    )

    $headers = Get-PreviewRunnerHeaders -Token $Token
    $headers["Content-Type"] = "application/json"
    $baseNodeUrl = "$BaseUrl/api/student/preview/nodes/$NodeId"
    $answerBank = Load-AnswerBank -Path $AnswerBankPath

    for ($pass = 1; $pass -le $MaxPasses; $pass++) {
        Wait-PreviewRunnerIfPaused -State $State
        $beforeNode = Get-CourseNodeById -Nodes (Get-CourseGraphNodes -BaseUrl $BaseUrl -Token $Token -CourseId $CourseId) -NodeId $NodeId
        if ($null -eq $beforeNode) {
            throw "Node $NodeId was not found in the course graph."
        }
        if ((Test-GraphNodeReachedTarget -Node $beforeNode -TargetMasteryScore $TargetMasteryScore) -and -not $ForceWorkspaceCycle) {
            Add-PreviewRunnerLog -State $State -Message ("Node already reached graph target {0}: {1} ({2})" -f $TargetMasteryScore, $NodeTitle, (Get-NodeScoreSummary -Node $beforeNode))
            return $beforeNode
        }

        if ((Test-NodeServerComplete -Node $beforeNode) -and $ForceWorkspaceCycle) {
            Add-PreviewRunnerLog -State $State -Message ("Forced workspace pass {0} start: {1} ({2})" -f $pass, $NodeTitle, (Get-NodeScoreSummary -Node $beforeNode))
        } elseif ([double]$beforeNode.previewScore -ge 100) {
            Add-PreviewRunnerLog -State $State -Message ("Graph completion pass {0} start: {1} ({2})" -f $pass, $NodeTitle, (Get-NodeScoreSummary -Node $beforeNode))
        } else {
            Add-PreviewRunnerLog -State $State -Message ("Pass {0} start: {1} score {2}" -f $pass, $NodeTitle, $beforeNode.previewScore)
        }

        $excludeQuestionIds = New-Object System.Collections.Generic.List[int]
        $session = Invoke-PreviewRunnerApi -Uri "$baseNodeUrl/start" -Method Post -Headers $headers -Body @{ excludeQuestionIds = @() }

        for ($i = 0; $i -lt $MaxQuestionsPerPass; $i++) {
            Wait-PreviewRunnerIfPaused -State $State
            $question = $session.question
            if (-not $question) {
                break
            }

            $questionKey = [string]$question.questionId
            $answer = if ($answerBank.ContainsKey($questionKey)) { $answerBank[$questionKey] } else { Get-DefaultAnswer -Question $question }
            $submit = Invoke-PreviewRunnerApi -Uri "$baseNodeUrl/submit" -Method Post -Headers $headers -Body (New-SubmitBody -Question $question -Answer $answer)

            if (-not $submit.isCorrect) {
                $correctAnswer = if ([int]$question.questionType -eq 2) { @($submit.correctAnswers) } else { $submit.correctAnswers[0] }
                $answerBank = Update-AnswerBankEntry -Path $AnswerBankPath -QuestionKey $questionKey -Answer $correctAnswer
                $submit = Invoke-PreviewRunnerApi -Uri "$baseNodeUrl/submit" -Method Post -Headers $headers -Body (New-SubmitBody -Question $question -Answer $correctAnswer)
            } else {
                $answerBank = Update-AnswerBankEntry -Path $AnswerBankPath -QuestionKey $questionKey -Answer $answer
            }

            [void]$excludeQuestionIds.Add([int]$question.questionId)
            Add-PreviewRunnerLog -State $State -Message ("Answer accepted: {0} Q{1} -> {2}" -f $NodeTitle, $question.questionId, ([double]$submit.masteryScore))

            if (Test-ShouldStopPreviewQuestionLoop -MasteryScore ([double]$submit.masteryScore) -ForceWorkspaceCycle:$ForceWorkspaceCycle -TargetMasteryScore $TargetMasteryScore) {
                break
            }

            try {
                if ($submit.reached) {
                    $session = Invoke-PreviewRunnerApi -Uri "$baseNodeUrl/start" -Method Post -Headers $headers -Body @{ excludeQuestionIds = @($excludeQuestionIds.ToArray()) }
                } else {
                    $session = Invoke-PreviewRunnerApi -Uri "$baseNodeUrl/next" -Method Post -Headers $headers -Body @{ excludeQuestionIds = @($excludeQuestionIds.ToArray()) }
                }
            } catch {
                Add-PreviewRunnerLog -State $State -Message ("Next question unavailable, ending this pass: {0}" -f $_.Exception.Message)
                break
            }
        }

        $afterNode = Get-CourseNodeById -Nodes (Get-CourseGraphNodes -BaseUrl $BaseUrl -Token $Token -CourseId $CourseId) -NodeId $NodeId
        Add-PreviewRunnerLog -State $State -Message ("Pass {0} end: {1} -> {2}" -f $pass, $NodeTitle, (Get-NodeScoreSummary -Node $afterNode))
        if ((Test-GraphNodeReachedTarget -Node $afterNode -TargetMasteryScore $TargetMasteryScore) -and -not $ForceWorkspaceCycle) {
            return $afterNode
        }
        if ($ForceWorkspaceCycle) {
            return $afterNode
        }
    }

    return Get-CourseNodeById -Nodes (Get-CourseGraphNodes -BaseUrl $BaseUrl -Token $Token -CourseId $CourseId) -NodeId $NodeId
}

function Invoke-CoursePageRelatedNodeRecovery {
    param(
        [Parameter(Mandatory = $true)]
        [string]$BaseUrl,

        [Parameter(Mandatory = $true)]
        [string]$Token,

        [Parameter(Mandatory = $true)]
        [int]$TargetNodeId,

        [Parameter(Mandatory = $true)]
        [string]$TargetNodeTitle,

        [Parameter(Mandatory = $true)]
        [string]$AnswerBankPath,

        [Parameter(Mandatory = $true)]
        [hashtable]$State,

        [ValidateSet("PreviewOnly", "AfterclassOnly", "Both")]
        [string]$ProgressMode = "PreviewOnly",

        [int]$CourseId = 2,

        [double]$TargetMasteryScore = 100.0
    )

    try {
        $relatedNodes = @(Get-CourseGraphRelatedNodes -BaseUrl $BaseUrl -Token $Token -NodeId $TargetNodeId -CourseId $CourseId)
    } catch {
        Add-PreviewRunnerLog -State $State -Message ("Related-node recovery skipped, graph context unavailable: {0} | {1}" -f $TargetNodeTitle, $_.Exception.Message)
        return
    }

    if ($relatedNodes.Count -eq 0) {
        Add-PreviewRunnerLog -State $State -Message ("Related-node recovery skipped, no graph neighbors: {0}" -f $TargetNodeTitle)
        return
    }

    Add-PreviewRunnerLog -State $State -Message ("Related-node recovery start: {0}; neighbors={1}" -f $TargetNodeTitle, (($relatedNodes | ForEach-Object { "{0}:{1}({2})" -f $_.relation, $_.title, $_.id }) -join "; "))
    foreach ($related in $relatedNodes) {
        Wait-PreviewRunnerIfPaused -State $State
        $relatedTitle = if ([string]::IsNullOrWhiteSpace([string]$related.title)) { "node $($related.id)" } else { [string]$related.title }
        foreach ($recoveryStep in Get-CoursePageRecoverySteps -ProgressMode $ProgressMode) {
            if ($recoveryStep -eq "workspace") {
                try {
                    [void](Invoke-PreviewNodeProgression -BaseUrl $BaseUrl -Token $Token -NodeId ([int]$related.id) -NodeTitle $relatedTitle -AnswerBankPath $AnswerBankPath -State $State -CourseId $CourseId -MaxPasses 1 -MaxQuestionsPerPass (Get-PreviewRecoveryQuestionLimit) -ForceWorkspaceCycle -TargetMasteryScore $TargetMasteryScore)
                } catch {
                    Add-PreviewRunnerLog -State $State -Message ("Related workspace recovery failed: {0} via {1} ({2}) | {3}" -f $TargetNodeTitle, $relatedTitle, $related.id, $_.Exception.Message)
                }
            } elseif ($recoveryStep -eq "afterclass") {
                try {
                    [void](Invoke-AfterclassNodePractice -BaseUrl $BaseUrl -Token $Token -NodeId ([int]$related.id) -NodeTitle $relatedTitle -AnswerBankPath $AnswerBankPath -State $State -QuestionCount 5)
                } catch {
                    Add-PreviewRunnerLog -State $State -Message ("Related afterclass recovery failed: {0} via {1} ({2}) | {3}" -f $TargetNodeTitle, $relatedTitle, $related.id, $_.Exception.Message)
                }
            }
        }
    }
}

function Sync-PreviewRunnerProgress {
    param(
        [Parameter(Mandatory = $true)]
        [string]$BaseUrl,

        [Parameter(Mandatory = $true)]
        [string]$Token,

        [Parameter(Mandatory = $true)]
        [hashtable]$State,

        [int]$CourseId = 2,

        [double]$TargetPscThreshold = 0.995
    )

    $nodes = Get-CourseMasteryNodes -BaseUrl $BaseUrl -Token $Token -CourseId $CourseId
    $remaining = @($nodes | Where-Object { $_.canBindQuiz -and -not (Test-NodeServerComplete -Node $_ -TargetPscThreshold $TargetPscThreshold) })
    $State.RemainingCount = $remaining.Count

    foreach ($target in @($State.Targets)) {
        $latest = Get-CourseNodeById -Nodes $nodes -NodeId ([int]$target.id)
        if ($latest) {
            $target.currentScore = [double](Get-NodeProgressScore -Node $latest)
            if (Test-NodeServerComplete -Node $latest -TargetPscThreshold $TargetPscThreshold) {
                $target.status = "CoursePageVerified100"
            } elseif ($target.status -eq "Pending") {
                $target.status = "Running"
            }
        }
    }
}

function Start-PreviewRunner {
    param(
        [Parameter(Mandatory = $true)]
        [string]$BaseUrl,

        [Parameter(Mandatory = $true)]
        [string]$LoginAccount,

        [Parameter(Mandatory = $true)]
        [string]$Password,

        [Parameter(Mandatory = $true)]
        [string]$AnswerBankPath,

        [Parameter(Mandatory = $true)]
        [hashtable]$State,

        [int]$CourseId = 2,

        [int]$TargetCount = 2,

        [int]$CandidateLimit = 20,

        [int]$MaxMasteryCyclesPerNode = 30,

        [int]$NoGrowthSkipCycles = 5,

        [string]$PauseFilePath = "",

        [ValidateSet("PreviewOnly", "AfterclassOnly", "Both")]
        [string]$ProgressMode = "PreviewOnly",

        [ValidateRange(95, 100)]
        [int]$TargetPercent = 100
    )

    $State.IsRunning = $true
    $State.IsCompleted = $false
    $State.HasError = $false
    $State.ErrorMessage = ""
    $State.StartedAt = Get-Date
    $State.CourseId = $CourseId
    $State.PauseFilePath = $PauseFilePath
    $State.Logs.Clear()
    $State.Targets.Clear()
    $targetPscThreshold = Get-TargetPscThreshold -TargetPercent $TargetPercent
    $targetMasteryScore = [double]$TargetPercent
    Save-PreviewRunnerSnapshot -State $State
    Add-PreviewRunnerLog -State $State -Message "Login started"

    try {
        $login = Login-PreviewRunner -BaseUrl $BaseUrl -LoginAccount $LoginAccount -Password $Password
        $State.Token = $login.Token
        $State.UserDisplayName = $login.DisplayName
        Add-PreviewRunnerLog -State $State -Message ("Login succeeded: {0}" -f $login.DisplayName)

        $nodes = Get-CourseMasteryNodes -BaseUrl $BaseUrl -Token $login.Token -CourseId $CourseId
        $candidateLimit = [Math]::Max($CandidateLimit, $TargetCount)
        if ($ProgressMode -eq "AfterclassOnly") {
            $selected = Select-RotatedAfterclassNodes -Nodes $nodes -Count $candidateLimit
        } else {
            $initialGraphNodes = Get-CourseGraphNodes -BaseUrl $BaseUrl -Token $login.Token -CourseId $CourseId
            $selected = Select-LowestGraphIncompletePreviewNodes -PageNodes $nodes -GraphNodes $initialGraphNodes -Count $candidateLimit -TargetPscThreshold $targetPscThreshold
        }
        $State.RemainingCount = @($nodes | Where-Object { $_.canBindQuiz -and -not (Test-NodeServerComplete -Node $_ -TargetPscThreshold $targetPscThreshold) }).Count
        $State.TotalSelected = $TargetCount

        if ($ProgressMode -eq "AfterclassOnly") {
            Add-PreviewRunnerLog -State $State -Message ("Candidate pool: {0} randomized cyclic afterclass nodes; afterclass submit target: {1}; mode: {2}; targetPercent ignored" -f $selected.Count, $TargetCount, $ProgressMode)
        } else {
            Add-PreviewRunnerLog -State $State -Message ("Candidate pool: {0} lowest graph-incomplete course-page nodes; success target: {1}; mode: {2}; targetPercent: {3}; targetPsc: {4}" -f $selected.Count, $TargetCount, $ProgressMode, $TargetPercent, $targetPscThreshold)
        }
        foreach ($candidate in @($selected | Select-Object -First ([Math]::Min(5, $selected.Count)))) {
            Add-PreviewRunnerLog -State $State -Message ("Candidate: {0} ({1}) {2}" -f $candidate.title, $candidate.id, (Get-NodeScoreSummary -Node $candidate))
        }

        $successCount = 0
        $learningFallbackFailureCount = 0
        $learningFallbackDisabled = $false
        foreach ($node in $selected) {
            Wait-PreviewRunnerIfPaused -State $State
            if ($successCount -ge $TargetCount) {
                break
            }

            $target = [pscustomobject]@{
                id = [int]$node.id
                title = [string]$node.title
                initialScore = [double](Get-NodeProgressScore -Node $node)
                currentScore = [double](Get-NodeProgressScore -Node $node)
                status = "Pending"
            }
            [void]$State.Targets.Add($target)
            Save-PreviewRunnerSnapshot -State $State

            $State.CurrentNodeId = [int]$target.id
            $State.CurrentNodeTitle = [string]$target.title
            $target.status = "Running"

            try {
                if ($ProgressMode -eq "AfterclassOnly") {
                    Add-PreviewRunnerLog -State $State -Message ("Afterclass cyclic attempt: {0} ({1})" -f $target.title, $target.id)
                    $afterclassSubmit = Invoke-AfterclassNodePractice -BaseUrl $BaseUrl -Token $login.Token -NodeId ([int]$target.id) -NodeTitle ([string]$target.title) -AnswerBankPath $AnswerBankPath -State $State -QuestionCount 5
                    if ($null -ne $afterclassSubmit) {
                        $target.status = "AfterclassSubmitted"
                        $successCount++
                    } else {
                        $target.status = "AfterclassNoQuestions"
                    }
                    $State.RemainingCount = [Math]::Max(0, $TargetCount - $successCount)
                    Save-PreviewRunnerSnapshot -State $State
                    continue
                }

                if ($ProgressMode -eq "Both") {
                    $beforeGraphNodes = Get-CourseGraphNodes -BaseUrl $BaseUrl -Token $login.Token -CourseId $CourseId
                    $beforeGraphNode = Get-CourseNodeById -Nodes $beforeGraphNodes -NodeId ([int]$target.id)
                    if (Test-NodeServerComplete -Node $beforeGraphNode) {
                        $target.status = "Graph100PageNot100"
                        Add-PreviewRunnerLog -State $State -Message ("Both mode skipped, graph already complete but course-page is below target {0}%: {1} page=({2}); graph=({3})" -f $TargetPercent, $target.title, (Get-NodeScoreSummary -Node $node), (Get-NodeScoreSummary -Node $beforeGraphNode))
                        continue
                    }

                    $previewPassCount = Get-BothModePreviewPassCount
                    $lastPageScore = [double](Get-NodeProgressScore -Node $node)
                    $noGrowthCycles = 0
                    Add-PreviewRunnerLog -State $State -Message ("Both mode course-page target start: {0} ({1}); previewPassesPerCycle={2}; afterclassPassesPerCycle=1" -f $target.title, $target.id, $previewPassCount)

                    for ($cycle = 1; $cycle -le $MaxMasteryCyclesPerNode; $cycle++) {
                        Wait-PreviewRunnerIfPaused -State $State
                        Add-PreviewRunnerLog -State $State -Message ("Both mode cycle {0}/{1}: {2} ({3})" -f $cycle, $MaxMasteryCyclesPerNode, $target.title, $target.id)

                        for ($bothPass = 1; $bothPass -le $previewPassCount; $bothPass++) {
                            Wait-PreviewRunnerIfPaused -State $State
                            Add-PreviewRunnerLog -State $State -Message ("Both mode preview pass {0}/{1}: {2} ({3})" -f $bothPass, $previewPassCount, $target.title, $target.id)
                            [void](Invoke-PreviewNodeProgression -BaseUrl $BaseUrl -Token $login.Token -NodeId ([int]$target.id) -NodeTitle ([string]$target.title) -AnswerBankPath $AnswerBankPath -State $State -CourseId $CourseId -MaxPasses 1 -MaxQuestionsPerPass (Get-PreviewRecoveryQuestionLimit) -ForceWorkspaceCycle -TargetMasteryScore $targetMasteryScore)
                        }

                        try {
                            [void](Invoke-AfterclassNodePractice -BaseUrl $BaseUrl -Token $login.Token -NodeId ([int]$target.id) -NodeTitle ([string]$target.title) -AnswerBankPath $AnswerBankPath -State $State -QuestionCount 5)
                        } catch {
                            Add-PreviewRunnerLog -State $State -Message ("Both mode afterclass failed, continuing verification: {0} ({1}) | {2}" -f $target.title, $target.id, $_.Exception.Message)
                        }

                        Sync-PreviewRunnerProgress -BaseUrl $BaseUrl -Token $login.Token -State $State -CourseId $CourseId -TargetPscThreshold $targetPscThreshold
                        $verifyPageNodes = Get-CourseMasteryNodes -BaseUrl $BaseUrl -Token $login.Token -CourseId $CourseId
                        $verifiedPageNode = Get-CourseNodeById -Nodes $verifyPageNodes -NodeId ([int]$target.id)
                        if ($verifiedPageNode) {
                            $target.currentScore = [double](Get-NodeProgressScore -Node $verifiedPageNode)
                            Add-PreviewRunnerLog -State $State -Message ("Both mode course-page verification: {0} ({1}) {2}" -f $target.title, $target.id, (Get-NodeScoreSummary -Node $verifiedPageNode))
                        }

                        if (Test-NodeServerComplete -Node $verifiedPageNode -TargetPscThreshold $targetPscThreshold) {
                            $target.status = "CoursePageVerified100"
                            $successCount++
                            Add-PreviewRunnerLog -State $State -Message ("Both mode final course-page verification OK for target {0}%: {1} ({2})" -f $TargetPercent, $target.title, (Get-NodeScoreSummary -Node $verifiedPageNode))
                            break
                        }

                        $currentPageScore = if ($verifiedPageNode) { [double]$verifiedPageNode.psc } else { 0.0 }
                        if ($currentPageScore -le ($lastPageScore + 0.000001)) {
                            $noGrowthCycles++
                        } else {
                            $noGrowthCycles = 0
                            $lastPageScore = $currentPageScore
                        }

                        if ($noGrowthCycles -ge $NoGrowthSkipCycles) {
                            $target.status = "NoPscGrowth"
                            Add-PreviewRunnerLog -State $State -Message ("Both mode no course-page psc growth for {0} cycles: {1}. Continuing with next candidate." -f $NoGrowthSkipCycles, $target.title)
                            break
                        }
                    }

                    if ($target.status -eq "Running") {
                        $target.status = "PageNot100"
                        Add-PreviewRunnerLog -State $State -Message ("Both mode course-page still below target {0}% after max cycles: {1}" -f $TargetPercent, $target.title)
                    }
                    continue
                }

                $beforeGraphNodes = Get-CourseGraphNodes -BaseUrl $BaseUrl -Token $login.Token -CourseId $CourseId
                $beforeGraphNode = Get-CourseNodeById -Nodes $beforeGraphNodes -NodeId ([int]$target.id)
                if ((-not (Test-NodeServerComplete -Node $beforeGraphNode)) -and (Test-ShouldRunPreviewStep -ProgressMode $ProgressMode)) {
                    [void](Invoke-PreviewNodeProgression -BaseUrl $BaseUrl -Token $login.Token -NodeId ([int]$target.id) -NodeTitle ([string]$target.title) -AnswerBankPath $AnswerBankPath -State $State -CourseId $CourseId -MaxPasses 12 -TargetMasteryScore $targetMasteryScore)
                } elseif (-not (Test-ShouldRunPreviewStep -ProgressMode $ProgressMode)) {
                    Add-PreviewRunnerLog -State $State -Message ("Preview step skipped by selected mode: {0}" -f $target.title)
                } else {
                    Add-PreviewRunnerLog -State $State -Message ("Graph already complete, checking course-page psc: {0} ({1})" -f $target.title, (Get-NodeScoreSummary -Node $beforeGraphNode))
                }

                Sync-PreviewRunnerProgress -BaseUrl $BaseUrl -Token $login.Token -State $State -CourseId $CourseId -TargetPscThreshold $targetPscThreshold
                $verifyPageNodes = Get-CourseMasteryNodes -BaseUrl $BaseUrl -Token $login.Token -CourseId $CourseId
                $verifiedPageNode = Get-CourseNodeById -Nodes $verifyPageNodes -NodeId ([int]$target.id)
                $verifyGraphNodes = Get-CourseGraphNodes -BaseUrl $BaseUrl -Token $login.Token -CourseId $CourseId
                $verifiedGraphNode = Get-CourseNodeById -Nodes $verifyGraphNodes -NodeId ([int]$target.id)

                if ((Test-ShouldRunCoursePageRecovery -PageNode $verifiedPageNode -TargetPscThreshold $targetPscThreshold) -and (Test-NodeServerComplete -Node $verifiedGraphNode)) {
                    $target.status = "Graph100PageNot100"
                    if ($verifiedPageNode) {
                        $target.currentScore = [double](Get-NodeProgressScore -Node $verifiedPageNode)
                    }
                    Add-PreviewRunnerLog -State $State -Message ("Skipping graph-complete course-page-lagging node: {0} page=({1}); graph=({2})" -f $target.title, (Get-NodeScoreSummary -Node $verifiedPageNode), (Get-NodeScoreSummary -Node $verifiedGraphNode))
                    continue
                }

                if (Test-ShouldRunCoursePageRecovery -PageNode $verifiedPageNode -TargetPscThreshold $targetPscThreshold) {
                    $lastPageScore = if ($verifiedPageNode) { [double]$verifiedPageNode.psc } else { 0.0 }
                    $noGrowthCycles = 0
                    for ($cycle = 1; $cycle -le $MaxMasteryCyclesPerNode; $cycle++) {
                        Wait-PreviewRunnerIfPaused -State $State
                        Add-PreviewRunnerLog -State $State -Message ("Course-page cycle {0}/{1}: {2} current {3}" -f $cycle, $MaxMasteryCyclesPerNode, $target.title, (Get-NodeScoreSummary -Node $verifiedPageNode))
                        foreach ($recoveryStep in Get-CoursePageRecoverySteps -ProgressMode $ProgressMode) {
                            if ($recoveryStep -eq "workspace") {
                                [void](Invoke-PreviewNodeProgression -BaseUrl $BaseUrl -Token $login.Token -NodeId ([int]$target.id) -NodeTitle ([string]$target.title) -AnswerBankPath $AnswerBankPath -State $State -CourseId $CourseId -MaxPasses 1 -MaxQuestionsPerPass (Get-PreviewRecoveryQuestionLimit) -ForceWorkspaceCycle -TargetMasteryScore $targetMasteryScore)
                            } elseif ($recoveryStep -eq "afterclass") {
                                try {
                                    [void](Invoke-AfterclassNodePractice -BaseUrl $BaseUrl -Token $login.Token -NodeId ([int]$target.id) -NodeTitle ([string]$target.title) -AnswerBankPath $AnswerBankPath -State $State -QuestionCount 5)
                                } catch {
                                    Add-PreviewRunnerLog -State $State -Message ("Afterclass recovery failed, continuing verification: {0} | {1}" -f $target.title, $_.Exception.Message)
                                }
                            }
                        }

                        Sync-PreviewRunnerProgress -BaseUrl $BaseUrl -Token $login.Token -State $State -CourseId $CourseId -TargetPscThreshold $targetPscThreshold
                        $verifyPageNodes = Get-CourseMasteryNodes -BaseUrl $BaseUrl -Token $login.Token -CourseId $CourseId
                        $verifiedPageNode = Get-CourseNodeById -Nodes $verifyPageNodes -NodeId ([int]$target.id)
                        $verifyGraphNodes = Get-CourseGraphNodes -BaseUrl $BaseUrl -Token $login.Token -CourseId $CourseId
                        $verifiedGraphNode = Get-CourseNodeById -Nodes $verifyGraphNodes -NodeId ([int]$target.id)

                        if (Test-NodeServerComplete -Node $verifiedPageNode -TargetPscThreshold $targetPscThreshold) {
                            Add-PreviewRunnerLog -State $State -Message ("Course-page verification reached target {0}% during forced workspace cycle: {1} ({2})" -f $TargetPercent, $target.title, (Get-NodeScoreSummary -Node $verifiedPageNode))
                            break
                        }

                        $currentPageScore = if ($verifiedPageNode) { [double]$verifiedPageNode.psc } else { 0.0 }
                        if ($currentPageScore -le ($lastPageScore + 0.000001)) {
                            $noGrowthCycles++
                        } else {
                            $noGrowthCycles = 0
                            $lastPageScore = $currentPageScore
                        }

                        if ($noGrowthCycles -ge $NoGrowthSkipCycles) {
                            Add-PreviewRunnerLog -State $State -Message ("No course-page psc growth for {0} cycles: {1}. Trying related graph nodes before skipping." -f $NoGrowthSkipCycles, $target.title)
                            Invoke-CoursePageRelatedNodeRecovery -BaseUrl $BaseUrl -Token $login.Token -TargetNodeId ([int]$target.id) -TargetNodeTitle ([string]$target.title) -AnswerBankPath $AnswerBankPath -State $State -ProgressMode $ProgressMode -CourseId $CourseId -TargetMasteryScore $targetMasteryScore

                            Sync-PreviewRunnerProgress -BaseUrl $BaseUrl -Token $login.Token -State $State -CourseId $CourseId -TargetPscThreshold $targetPscThreshold
                            $verifyPageNodes = Get-CourseMasteryNodes -BaseUrl $BaseUrl -Token $login.Token -CourseId $CourseId
                            $verifiedPageNode = Get-CourseNodeById -Nodes $verifyPageNodes -NodeId ([int]$target.id)
                            $verifyGraphNodes = Get-CourseGraphNodes -BaseUrl $BaseUrl -Token $login.Token -CourseId $CourseId
                            $verifiedGraphNode = Get-CourseNodeById -Nodes $verifyGraphNodes -NodeId ([int]$target.id)

                            if (Test-NodeServerComplete -Node $verifiedPageNode -TargetPscThreshold $targetPscThreshold) {
                                Add-PreviewRunnerLog -State $State -Message ("Course-page verification reached target {0}% after related-node recovery: {1} ({2})" -f $TargetPercent, $target.title, (Get-NodeScoreSummary -Node $verifiedPageNode))
                                break
                            }

                            $currentPageScore = if ($verifiedPageNode) { [double]$verifiedPageNode.psc } else { 0.0 }
                            if ($currentPageScore -gt ($lastPageScore + 0.000001)) {
                                Add-PreviewRunnerLog -State $State -Message ("Course-page psc grew after related-node recovery: {0} {1} -> {2}" -f $target.title, $lastPageScore, $currentPageScore)
                                $lastPageScore = $currentPageScore
                                $noGrowthCycles = 0
                                continue
                            }

                            Add-PreviewRunnerLog -State $State -Message ("No course-page psc growth after related-node recovery: {0}. Continuing with next candidate." -f $target.title)
                            break
                        }
                    }
                }

                if (-not (Test-NodeServerComplete -Node $verifiedPageNode -TargetPscThreshold $targetPscThreshold)) {
                    Add-PreviewRunnerLog -State $State -Message ("Course-page still below target {0}% after selected mode steps: {1} page=({2})" -f $TargetPercent, $target.title, (Get-NodeScoreSummary -Node $verifiedPageNode))
                }

                if (Test-NodeServerComplete -Node $verifiedPageNode -TargetPscThreshold $targetPscThreshold) {
                    $target.currentScore = [double](Get-NodeProgressScore -Node $verifiedPageNode)
                    $target.status = "CoursePageVerified100"
                    $successCount++
                    Add-PreviewRunnerLog -State $State -Message ("Final course-page verification OK for target {0}%: {1} ({2})" -f $TargetPercent, $target.title, (Get-NodeScoreSummary -Node $verifiedPageNode))
                } elseif ($verifiedPageNode) {
                    $target.currentScore = [double](Get-NodeProgressScore -Node $verifiedPageNode)
                    $graphSummary = if ($verifiedGraphNode) { Get-NodeScoreSummary -Node $verifiedGraphNode } else { "missing" }
                    if (Test-NodeServerComplete -Node $verifiedGraphNode) {
                        $target.status = "Graph100PageNot100"
                        Add-PreviewRunnerLog -State $State -Message ("Graph is 100 but course-page psc is below target {0}%: {1} page=({2}); graph=({3})" -f $TargetPercent, $target.title, (Get-NodeScoreSummary -Node $verifiedPageNode), $graphSummary)
                    } else {
                        $target.status = "PageNot100"
                        Add-PreviewRunnerLog -State $State -Message ("Final course-page verification below target {0}%: {1} page=({2}); graph=({3})" -f $TargetPercent, $target.title, (Get-NodeScoreSummary -Node $verifiedPageNode), $graphSummary)
                    }
                } else {
                    $target.status = "VerifyMissing"
                    Add-PreviewRunnerLog -State $State -Message ("Final course-page verification missing node: {0} ({1})" -f $target.title, $target.id)
                }
            } catch {
                $target.status = "NodeFailed"
                Add-PreviewRunnerLog -State $State -Message ("Node failed, continuing with next selected node: {0} ({1}) | {2}" -f $target.title, $target.id, $_.Exception.Message)
                Sync-PreviewRunnerProgress -BaseUrl $BaseUrl -Token $login.Token -State $State -CourseId $CourseId -TargetPscThreshold $targetPscThreshold
            }
        }

        if ($successCount -lt $TargetCount) {
            Add-PreviewRunnerLog -State $State -Message ("Run ended before success target: success={0}; target={1}; attempted={2}; candidates={3}" -f $successCount, $TargetCount, $State.Targets.Count, $selected.Count)
        } else {
            Add-PreviewRunnerLog -State $State -Message ("Success target reached: {0}/{1}" -f $successCount, $TargetCount)
        }

        $State.IsCompleted = $true
        Add-PreviewRunnerLog -State $State -Message "Test run finished"
    } catch {
        $State.HasError = $true
        $State.ErrorMessage = $_.Exception.Message
        Add-PreviewRunnerLog -State $State -Message ("Error: {0}" -f $_.Exception.Message)
    } finally {
        $State.IsRunning = $false
        $State.CurrentNodeId = $null
        $State.CurrentNodeTitle = ""
        Save-PreviewRunnerSnapshot -State $State
    }
}
