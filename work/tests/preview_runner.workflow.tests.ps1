. "$PSScriptRoot\..\..\outputs\PreviewRunner.Core.ps1"

Describe "Runner workflow without live course submissions" {
    BeforeEach {
        $script:pageNode = [pscustomobject]@{ id = 1; title = "Smoke node"; psc = 0.90; displayPercent = 90; canBindQuiz = $true }
        $script:graphNode = [pscustomobject]@{ id = 1; title = "Smoke node"; previewScore = 90; currentScore = 90; reinforcementScore = 90; canBindQuiz = $true }
        Mock Login-PreviewRunner { [pscustomobject]@{ Token = "mock-token"; DisplayName = "Smoke user" } }
        Mock Get-CourseMasteryNodes { $script:pageNode }
        Mock Get-CourseGraphNodes { $script:graphNode }
        Mock Invoke-PreviewRunnerApi { throw "A live API request is forbidden in this test." }
        Mock Invoke-PreviewNodeProgression {
            $script:pageNode.psc = 1.0
            $script:pageNode.displayPercent = 100
            $script:graphNode.previewScore = 100
            $script:graphNode.currentScore = 100
            $script:graphNode.reinforcementScore = 100
            $script:graphNode
        }
        Mock Invoke-AfterclassNodePractice { [pscustomobject]@{ earnedScore = 5; maxScore = 5; scoreRate = 1 } }
    }

    It "finishes preview mode only after verifying course-page progress" {
        $state = New-PreviewRunnerState
        Start-PreviewRunner -BaseUrl "http://mock.invalid" -LoginAccount "mock" -Password "mock" -AnswerBankPath "unused.json" -State $state -TargetCount 1 -CandidateLimit 1 -ProgressMode PreviewOnly
        $state.HasError | Should Be $false
        $state.IsRunning | Should Be $false
        $state.IsCompleted | Should Be $true
        $state.Targets.Count | Should Be 1
        $state.Targets[0].status | Should Be "CoursePageVerified100"
        Assert-MockCalled Invoke-AfterclassNodePractice -Times 0 -Exactly -Scope It
        Assert-MockCalled Invoke-PreviewRunnerApi -Times 0 -Exactly -Scope It
    }

    It "runs both-mode preview passes followed by afterclass and page verification" {
        $state = New-PreviewRunnerState
        Start-PreviewRunner -BaseUrl "http://mock.invalid" -LoginAccount "mock" -Password "mock" -AnswerBankPath "unused.json" -State $state -TargetCount 1 -CandidateLimit 1 -ProgressMode Both
        $state.HasError | Should Be $false
        $state.Targets[0].status | Should Be "CoursePageVerified100"
        Assert-MockCalled Invoke-PreviewNodeProgression -Times 5 -Exactly -Scope It
        Assert-MockCalled Invoke-AfterclassNodePractice -Times 1 -Exactly -Scope It
        Assert-MockCalled Invoke-PreviewRunnerApi -Times 0 -Exactly -Scope It
    }

    It "submits afterclass mode without invoking preview" {
        $state = New-PreviewRunnerState
        Start-PreviewRunner -BaseUrl "http://mock.invalid" -LoginAccount "mock" -Password "mock" -AnswerBankPath "unused.json" -State $state -TargetCount 1 -CandidateLimit 1 -ProgressMode AfterclassOnly
        $state.HasError | Should Be $false
        $state.RemainingCount | Should Be 0
        $state.Targets[0].status | Should Be "AfterclassSubmitted"
        Assert-MockCalled Invoke-PreviewNodeProgression -Times 0 -Exactly -Scope It
        Assert-MockCalled Invoke-AfterclassNodePractice -Times 1 -Exactly -Scope It
        Assert-MockCalled Invoke-PreviewRunnerApi -Times 0 -Exactly -Scope It
    }

    It "reports a login failure and restores the stopped state" {
        Mock Login-PreviewRunner { throw "Simulated authentication failure" }
        $state = New-PreviewRunnerState
        Start-PreviewRunner -BaseUrl "http://mock.invalid" -LoginAccount "mock" -Password "mock" -AnswerBankPath "unused.json" -State $state -TargetCount 1 -CandidateLimit 1
        $state.HasError | Should Be $true
        $state.IsRunning | Should Be $false
        $state.IsCompleted | Should Be $false
        $state.ErrorMessage | Should Match "Simulated authentication failure"
        Assert-MockCalled Invoke-PreviewRunnerApi -Times 0 -Exactly -Scope It
    }

    It "does not submit anything when all course-page nodes already reached the target" {
        $script:pageNode.psc = 1.0
        $script:pageNode.displayPercent = 100
        $state = New-PreviewRunnerState
        Start-PreviewRunner -BaseUrl "http://mock.invalid" -LoginAccount "mock" -Password "mock" -AnswerBankPath "unused.json" -State $state -TargetCount 9999 -CandidateLimit 9999
        $state.HasError | Should Be $false
        $state.Targets.Count | Should Be 0
        ($state.Logs -join "`n") | Should Match "success=0; target=9999; attempted=0; candidates=0"
        Assert-MockCalled Invoke-PreviewNodeProgression -Times 0 -Exactly -Scope It
        Assert-MockCalled Invoke-AfterclassNodePractice -Times 0 -Exactly -Scope It
        Assert-MockCalled Invoke-PreviewRunnerApi -Times 0 -Exactly -Scope It
    }
}
