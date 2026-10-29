param(
    [Parameter(Mandatory = $true)]
    [string]$LoginAccount,

    [Parameter(Mandatory = $true)]
    [string]$Password,

    [string]$BaseUrl = "http://47.117.117.212",

    [int]$CourseId = 2,

    [int]$TargetCount = 2,

    [int]$CandidateLimit = 120,

    [int]$MaxMasteryCyclesPerNode = 30,

    [int]$NoGrowthSkipCycles = 5,

    [Parameter(Mandatory = $true)]
    [string]$AnswerBankPath,

    [Parameter(Mandatory = $true)]
    [string]$SnapshotPath,

    [Parameter(Mandatory = $true)]
    [string]$LogFilePath,

    [string]$PauseFilePath = "",

    [ValidateSet("PreviewOnly", "AfterclassOnly", "Both")]
    [string]$ProgressMode = "PreviewOnly",

    [ValidateRange(95, 100)]
    [int]$TargetPercent = 100
)

$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $scriptDir "PreviewRunner.Core.ps1")

$state = New-PreviewRunnerState
$state.SnapshotPath = $SnapshotPath
$state.LogFilePath = $LogFilePath
$state.PauseFilePath = $PauseFilePath

$dir = Split-Path -Parent $SnapshotPath
if ($dir -and -not (Test-Path -LiteralPath $dir)) {
    New-Item -ItemType Directory -Path $dir | Out-Null
}

Start-PreviewRunner -BaseUrl $BaseUrl -LoginAccount $LoginAccount -Password $Password -AnswerBankPath $AnswerBankPath -State $state -CourseId $CourseId -TargetCount $TargetCount -CandidateLimit $CandidateLimit -MaxMasteryCyclesPerNode $MaxMasteryCyclesPerNode -NoGrowthSkipCycles $NoGrowthSkipCycles -PauseFilePath $PauseFilePath -ProgressMode $ProgressMode -TargetPercent $TargetPercent
