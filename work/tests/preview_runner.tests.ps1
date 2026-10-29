. "$PSScriptRoot\..\..\outputs\PreviewRunner.Core.ps1"

Describe "Get-TargetPscThreshold" {
    It "uses the historical rounded-display threshold for 100 percent" {
        Get-TargetPscThreshold -TargetPercent 100 | Should Be 0.995
    }

    It "uses the selected psc percentage for lower target tiers" {
        Get-TargetPscThreshold -TargetPercent 95 | Should Be 0.95
        Get-TargetPscThreshold -TargetPercent 99 | Should Be 0.99
    }
}

Describe "Select-LowestPreviewNodes" {
    It "returns the two lowest quiz-bindable nodes below 100" {
        $nodes = @(
            [pscustomobject]@{ id = 1; title = "A"; previewScore = 96.3; canBindQuiz = $true },
            [pscustomobject]@{ id = 2; title = "B"; previewScore = 88.5; canBindQuiz = $true },
            [pscustomobject]@{ id = 3; title = "C"; previewScore = 88.5; canBindQuiz = $true },
            [pscustomobject]@{ id = 4; title = "D"; previewScore = 77.0; canBindQuiz = $false },
            [pscustomobject]@{ id = 5; title = "E"; previewScore = 100.0; canBindQuiz = $true },
            [pscustomobject]@{ id = 6; title = "F"; previewScore = 90.1; canBindQuiz = $true }
        )

        $selected = Select-LowestPreviewNodes -Nodes $nodes -Count 2

        $selected.Count | Should Be 2
        $selected[0].id | Should Be 2
        $selected[1].id | Should Be 3
    }

    It "uses course graph completion fields instead of course-page psc" {
        $nodes = @(
            [pscustomobject]@{ id = 1; title = "A"; previewScore = 100.0; currentScore = 100.0; reinforcementScore = 100.0; canBindQuiz = $true },
            [pscustomobject]@{ id = 2; title = "B"; previewScore = 100.0; currentScore = 76.0; reinforcementScore = 100.0; canBindQuiz = $true },
            [pscustomobject]@{ id = 3; title = "C"; previewScore = 85.0; currentScore = 85.0; reinforcementScore = 85.0; canBindQuiz = $true }
        )

        $selected = Select-LowestPreviewNodes -Nodes $nodes -Count 2

        $selected.Count | Should Be 2
        $selected[0].id | Should Be 2
        $selected[1].id | Should Be 3
    }

    It "excludes course-page nodes that already reached the selected target psc" {
        $nodes = @(
            [pscustomobject]@{ id = 1; title = "Target reached"; psc = 0.96; displayPercent = 96; canBindQuiz = $true },
            [pscustomobject]@{ id = 2; title = "Target low"; psc = 0.94; displayPercent = 94; canBindQuiz = $true }
        )

        $selected = Select-LowestPreviewNodes -Nodes $nodes -Count 2 -TargetPscThreshold 0.95

        $selected.Count | Should Be 1
        $selected[0].id | Should Be 2
    }
}

Describe "Select-SequentialAfterclassNodes" {
    It "keeps course-page order and does not filter completed nodes" {
        $nodes = @(
            [pscustomobject]@{ id = 10; title = "First"; psc = 1.0; displayPercent = 100; canBindQuiz = $true },
            [pscustomobject]@{ id = 11; title = "Second"; psc = 0.3; displayPercent = 30; canBindQuiz = $true },
            [pscustomobject]@{ id = 12; title = "Hidden"; psc = 0.1; displayPercent = 10; canBindQuiz = $false },
            [pscustomobject]@{ id = 13; title = "Third"; psc = 0.5; displayPercent = 50; canBindQuiz = $true }
        )

        $selected = Select-SequentialAfterclassNodes -Nodes $nodes -Count 3

        $selected.Count | Should Be 3
        $selected[0].id | Should Be 10
        $selected[1].id | Should Be 11
        $selected[2].id | Should Be 13
    }
}

Describe "Select-RotatedAfterclassNodes" {
    It "starts at the selected index and wraps back to the beginning" {
        $nodes = @(
            [pscustomobject]@{ id = 10; title = "First"; canBindQuiz = $true },
            [pscustomobject]@{ id = 11; title = "Second"; canBindQuiz = $true },
            [pscustomobject]@{ id = 12; title = "Hidden"; canBindQuiz = $false },
            [pscustomobject]@{ id = 13; title = "Third"; canBindQuiz = $true }
        )

        $selected = Select-RotatedAfterclassNodes -Nodes $nodes -Count 5 -StartIndex 1

        $selected.Count | Should Be 5
        $selected[0].id | Should Be 11
        $selected[1].id | Should Be 13
        $selected[2].id | Should Be 10
        $selected[3].id | Should Be 11
        $selected[4].id | Should Be 13
    }
}

Describe "Select-LowestGraphIncompletePreviewNodes" {
    It "skips page-low nodes when their graph scores are already complete" {
        $pageNodes = @(
            [pscustomobject]@{ id = 1; title = "Graph done"; psc = 0.0; displayPercent = 0; canBindQuiz = $true },
            [pscustomobject]@{ id = 2; title = "Graph low"; psc = 0.2; displayPercent = 20; canBindQuiz = $true },
            [pscustomobject]@{ id = 3; title = "Graph lower"; psc = 0.1; displayPercent = 10; canBindQuiz = $true }
        )
        $graphNodes = @(
            [pscustomobject]@{ id = 1; title = "Graph done"; previewScore = 100.0; currentScore = 100.0; reinforcementScore = 100.0 },
            [pscustomobject]@{ id = 2; title = "Graph low"; previewScore = 80.0; currentScore = 100.0; reinforcementScore = 100.0 },
            [pscustomobject]@{ id = 3; title = "Graph lower"; previewScore = 90.0; currentScore = 90.0; reinforcementScore = 90.0 }
        )

        $selected = Select-LowestGraphIncompletePreviewNodes -PageNodes $pageNodes -GraphNodes $graphNodes -Count 3

        $selected.Count | Should Be 2
        $selected[0].id | Should Be 3
        $selected[1].id | Should Be 2
    }

    It "skips page nodes that already reached the selected target psc" {
        $pageNodes = @(
            [pscustomobject]@{ id = 1; title = "Page target reached"; psc = 0.96; displayPercent = 96; canBindQuiz = $true },
            [pscustomobject]@{ id = 2; title = "Page target low"; psc = 0.94; displayPercent = 94; canBindQuiz = $true }
        )
        $graphNodes = @(
            [pscustomobject]@{ id = 1; title = "Page target reached"; previewScore = 50.0; currentScore = 50.0; reinforcementScore = 50.0 },
            [pscustomobject]@{ id = 2; title = "Page target low"; previewScore = 50.0; currentScore = 50.0; reinforcementScore = 50.0 }
        )

        $selected = Select-LowestGraphIncompletePreviewNodes -PageNodes $pageNodes -GraphNodes $graphNodes -Count 2 -TargetPscThreshold 0.95

        $selected.Count | Should Be 1
        $selected[0].id | Should Be 2
    }
}

Describe "New-LearningSubmitBody" {
    It "matches the frontend payload shape for multiple-choice learning answers" {
        $question = [pscustomobject]@{
            questionId = 123
            questionType = 2
        }

        $body = New-LearningSubmitBody -Question $question -Answer @("A", "C")

        $body.answer.questionId | Should Be "123"
        $body.answer.answerText | Should Be "A,C"
        $body.answer.answerList.Count | Should Be 0
    }
}

Describe "New-SubmitBody" {
    It "normalizes preview multiple-choice answers to a string list" {
        $question = [pscustomobject]@{
            questionId = 456
            questionType = 2
        }

        $body = New-SubmitBody -Question $question -Answer "A,C"

        $body.questionId | Should Be 456
        $body.answerList.Count | Should Be 2
        $body.answerList[0] | Should Be "A"
        $body.answerList[1] | Should Be "C"
    }
}

Describe "Get-IntentionalWrongAnswer" {
    It "uses the opposite true/false answer when the correct answer is known" {
        $question = [pscustomobject]@{
            questionId = 1543
            questionType = 4
            options = @(
                [pscustomobject]@{ key = "T"; content = "true" },
                [pscustomobject]@{ key = "F"; content = "false" }
            )
        }

        Get-IntentionalWrongAnswer -Question $question -KnownCorrectAnswer "T" | Should Be "F"
    }

    It "avoids a known single-choice correct answer" {
        $question = [pscustomobject]@{
            questionId = 100
            questionType = 1
            options = @(
                [pscustomobject]@{ key = "A"; content = "a" },
                [pscustomobject]@{ key = "B"; content = "b" }
            )
        }

        Get-IntentionalWrongAnswer -Question $question -KnownCorrectAnswer "A" | Should Be "B"
    }

    It "chooses an option outside a known multiple-choice answer set" {
        $question = [pscustomobject]@{
            questionId = 101
            questionType = 2
            options = @(
                [pscustomobject]@{ key = "A"; content = "a" },
                [pscustomobject]@{ key = "B"; content = "b" },
                [pscustomobject]@{ key = "C"; content = "c" }
            )
        }

        Get-IntentionalWrongAnswer -Question $question -KnownCorrectAnswer @("A", "C") | Should Be "B"
    }

    It "uses a sentinel wrong text for fill-in questions" {
        $question = [pscustomobject]@{
            questionId = 102
            questionType = 3
        }

        Get-IntentionalWrongAnswer -Question $question | Should Be "__preview_runner_wrong_answer__"
    }
}

Describe "Test-ShouldForceWorkspaceCycle" {
    It "forces workspace progression when graph is complete but course-page mastery is not" {
        $pageNode = [pscustomobject]@{
            id = 308
            title = "LTI系统时域描述"
            psc = 0.7944
            displayPercent = 79
        }
        $graphNode = [pscustomobject]@{
            id = 308
            title = "LTI系统时域描述"
            previewScore = 100.0
            currentScore = 100.0
            reinforcementScore = 100.0
        }

        Test-ShouldForceWorkspaceCycle -PageNode $pageNode -GraphNode $graphNode | Should Be $true
    }
}

Describe "Test-ShouldRunCoursePageRecovery" {
    It "runs recovery when course-page mastery is below 100 regardless of graph state" {
        $pageNode = [pscustomobject]@{
            id = 308
            title = "LTI系统时域描述"
            psc = 0.8188
            displayPercent = 82
        }

        Test-ShouldRunCoursePageRecovery -PageNode $pageNode | Should Be $true
    }
}

Describe "Get-CoursePageRecoverySteps" {
    It "returns a flat string sequence for preview-only mode" {
        $steps = @(Get-CoursePageRecoverySteps -ProgressMode "PreviewOnly")

        $steps.Count | Should Be 1
        $steps[0].GetType().FullName | Should Be "System.String"
        $steps[0] | Should Be "workspace"
    }

    It "uses afterclass after workspace when course-page mastery lags behind graph" {
        $steps = @(Get-CoursePageRecoverySteps -ProgressMode "Both")

        $steps.Count | Should Be 2
        $steps[0] | Should Be "workspace"
        $steps[1] | Should Be "afterclass"
    }

    It "supports preview-only recovery" {
        $steps = @(Get-CoursePageRecoverySteps -ProgressMode "PreviewOnly")

        $steps.Count | Should Be 1
        $steps[0] | Should Be "workspace"
    }

    It "supports afterclass-only recovery" {
        $steps = @(Get-CoursePageRecoverySteps -ProgressMode "AfterclassOnly")

        $steps.Count | Should Be 1
        $steps[0] | Should Be "afterclass"
    }
}

Describe "ConvertTo-CourseGraphRelatedNodes" {
    It "returns deduplicated incoming and outgoing graph neighbors" {
        $subgraph = [pscustomobject]@{
            parentContext = [pscustomobject]@{
                incomingFromUpper = @(
                    [pscustomobject]@{ nodeId = 305; title = "Up A"; nodeType = 3 },
                    [pscustomobject]@{ nodeId = 306; title = "Up B"; nodeType = 3 }
                )
                outgoingToUpper = @(
                    [pscustomobject]@{ nodeId = 306; title = "Up B duplicate"; nodeType = 3 },
                    [pscustomobject]@{ nodeId = 309; title = "Down A"; nodeType = 2 }
                )
            }
        }

        $related = @(ConvertTo-CourseGraphRelatedNodes -Subgraph $subgraph)

        $related.Count | Should Be 3
        $related[0].id | Should Be 305
        $related[0].relation | Should Be "incoming"
        $related[1].id | Should Be 306
        $related[2].id | Should Be 309
        $related[2].relation | Should Be "outgoing"
    }
}

Describe "Test-ShouldStopPreviewQuestionLoop" {
    It "does not stop forced workspace progression just because workspace mastery is 100" {
        Test-ShouldStopPreviewQuestionLoop -MasteryScore 100 -ForceWorkspaceCycle | Should Be $false
    }

    It "stops normal workspace progression when workspace mastery reaches 100" {
        Test-ShouldStopPreviewQuestionLoop -MasteryScore 100 | Should Be $true
    }

    It "stops preview progression at the selected lower target" {
        Test-ShouldStopPreviewQuestionLoop -MasteryScore 97.08 -TargetMasteryScore 97 | Should Be $true
    }
}

Describe "Test-GraphNodeReachedTarget" {
    It "uses the minimum graph score against the selected target" {
        $node = [pscustomobject]@{ previewScore = 99.23; currentScore = 99.23; reinforcementScore = 99.23 }

        Test-GraphNodeReachedTarget -Node $node -TargetMasteryScore 97 | Should Be $true
        Test-GraphNodeReachedTarget -Node $node -TargetMasteryScore 100 | Should Be $false
    }
}

Describe "Test-PreviewRunnerPaused" {
    It "detects an existing pause flag file" {
        $pauseFile = Join-Path ([System.IO.Path]::GetTempPath()) ("preview-runner-pause-{0}.flag" -f ([guid]::NewGuid()))
        Set-Content -LiteralPath $pauseFile -Value "paused"
        try {
            Test-PreviewRunnerPaused -PauseFilePath $pauseFile | Should Be $true
        } finally {
            Remove-Item -LiteralPath $pauseFile -Force -ErrorAction SilentlyContinue
        }
    }

    It "does not report paused when no pause flag path is set" {
        Test-PreviewRunnerPaused -PauseFilePath "" | Should Be $false
    }
}

Describe "Get-PreviewRecoveryQuestionLimit" {
    It "uses more than the normal 12-question pass for course-page recovery" {
        Get-PreviewRecoveryQuestionLimit | Should BeGreaterThan 12
    }
}

Describe "Test-ShouldRunPreviewStep" {
    It "does not run preview when mode is afterclass-only" {
        Test-ShouldRunPreviewStep -ProgressMode "AfterclassOnly" | Should Be $false
    }

    It "runs preview when mode is preview-only" {
        Test-ShouldRunPreviewStep -ProgressMode "PreviewOnly" | Should Be $true
    }
}

Describe "Get-BothModePreviewPassCount" {
    It "uses five preview passes before the afterclass pass" {
        Get-BothModePreviewPassCount | Should Be 5
    }
}

Describe "Save-PreviewRunnerSnapshot" {
    It "retries when the snapshot file is temporarily locked" {
        $tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ("preview-runner-test-{0}" -f ([guid]::NewGuid()))
        New-Item -ItemType Directory -Path $tempDir | Out-Null
        $snapshotPath = Join-Path $tempDir "snapshot.json"
        $readyPath = Join-Path $tempDir "ready.flag"
        Set-Content -LiteralPath $snapshotPath -Value "{}" -Encoding UTF8

        $job = Start-Job -ArgumentList $snapshotPath, $readyPath -ScriptBlock {
            param($SnapshotPath, $ReadyPath)
            $stream = [System.IO.File]::Open($SnapshotPath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
            try {
                Set-Content -LiteralPath $ReadyPath -Value "ready" -Encoding UTF8
                Start-Sleep -Milliseconds 500
            } finally {
                $stream.Dispose()
            }
        }

        try {
            $deadline = (Get-Date).AddSeconds(5)
            while (-not (Test-Path -LiteralPath $readyPath)) {
                if ((Get-Date) -gt $deadline) {
                    throw "Timed out waiting for lock holder."
                }
                Start-Sleep -Milliseconds 50
            }

            $state = New-PreviewRunnerState
            $state.SnapshotPath = $snapshotPath
            $state.UserDisplayName = "locked writer"
            $state.TotalSelected = 3

            Save-PreviewRunnerSnapshot -State $state

            $saved = Get-Content -Raw -LiteralPath $snapshotPath | ConvertFrom-Json
            $saved.userDisplayName | Should Be "locked writer"
            $saved.totalSelected | Should Be 3
        } finally {
            Wait-Job $job -Timeout 5 | Out-Null
            Remove-Job $job -Force -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}
