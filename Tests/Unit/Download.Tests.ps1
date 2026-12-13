# Parameters
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidGlobalVars', '', Justification = 'The fake client runs inside the functions under test; one global holds its routes and requests and is removed in AfterAll.')]
Param ()

BeforeAll {
    # Refuse to run elevated, as the other unit tests do
    If ((New-Object -TypeName Security.Principal.WindowsPrincipal -ArgumentList ([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) -eq $true) {
        throw "Run the unit tests in a session that isn't elevated."
    }
    # Load the three download functions from the script into this scope, without running the script
    $ScriptPath = (Resolve-Path -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath "..\..\ozo-lab-implement-prerequisites.ps1")).ProviderPath
    $Ast = [System.Management.Automation.Language.Parser]::ParseFile($ScriptPath, [ref]$null, [ref]$null)
    ForEach ($Name in @("Copy-OZOLabStream", "New-OZOLabHttpClient", "Save-OZOLabDownload")) {
        $Definition = $Ast.Find({ Param ($Node) $Node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $Node.Name -eq $Name }, $false)
        If ($null -eq $Definition) { throw ("The script has no function " + $Name + ".") }
        $null = New-Item -Path ("Function:\script:" + $Name) -Value $Definition.Body.GetScriptBlock() -Force
    }
    # New-OZOTestResponse function; builds a fake HttpResponseMessage with a status, an optional Location and a body
    $null = New-Item -Path "Function:\global:New-OZOTestResponse" -Force -Value {
        Param ([Int32]$Status, [String]$Location, [String]$Body)
        $Bytes = [System.Text.Encoding]::ASCII.GetBytes([String]$Body)
        $Content = [PSCustomObject]@{ Headers = [PSCustomObject]@{ ContentLength = [Int64]$Bytes.Length } }
        $Content | Add-Member -MemberType NoteProperty -Name Bytes -Value $Bytes
        $Content | Add-Member -MemberType ScriptMethod -Name ReadAsStreamAsync -Value { [System.Threading.Tasks.Task]::FromResult([Object](New-Object -TypeName System.IO.MemoryStream -ArgumentList (, $this.Bytes))) }
        $LocationUri = $null
        If ([String]::IsNullOrEmpty($Location) -eq $false) { $LocationUri = New-Object -TypeName System.Uri -ArgumentList $Location, ([System.UriKind]::RelativeOrAbsolute) }
        $Response = [PSCustomObject]@{ StatusCode = $Status; Headers = [PSCustomObject]@{ Location = $LocationUri }; Content = $Content }
        $Response | Add-Member -MemberType ScriptMethod -Name EnsureSuccessStatusCode -Value { If ($this.StatusCode -lt 200 -or $this.StatusCode -gt 299) { throw ("HTTP " + $this.StatusCode) }; $this }
        $Response | Add-Member -MemberType ScriptMethod -Name Dispose -Value { }
        $Response
    }
}

AfterAll {
    Remove-Item -Path "Function:\global:New-OZOTestResponse" -ErrorAction SilentlyContinue
    Remove-Variable -Name OZOTestHttp -Scope Global -ErrorAction SilentlyContinue
}

Describe "Save-OZOLabDownload redirects (PaulBlart F5)" {
    BeforeEach {
        # Routes: URI to response; every request is recorded
        $global:OZOTestHttp = @{ Routes = @{}; Requested = [System.Collections.Generic.List[String]]::new() }
        Mock -CommandName New-OZOLabHttpClient -MockWith {
            $Client = [PSCustomObject]@{}
            $Client | Add-Member -MemberType ScriptMethod -Name GetAsync -Value {
                Param ($RequestUri, $Option)
                $null = $Option
                [String] $Key = ([Uri]$RequestUri).AbsoluteUri
                $global:OZOTestHttp.Requested.Add($Key)
                If ($global:OZOTestHttp.Routes.ContainsKey($Key) -eq $false) { throw ("No fake route for " + $Key) }
                [System.Threading.Tasks.Task]::FromResult([Object]$global:OZOTestHttp.Routes[$Key])
            }
            $Client | Add-Member -MemberType ScriptMethod -Name Dispose -Value { }
            $Client
        }
        $script:OutFile = Join-Path -Path $TestDrive -ChildPath ([Guid]::NewGuid().Guid + ".partial")
    }
    It "follows https redirects, absolute and relative, and saves the final body" {
        $global:OZOTestHttp.Routes["https://a.invalid/start"] = New-OZOTestResponse -Status 302 -Location "https://b.invalid/next"
        $global:OZOTestHttp.Routes["https://b.invalid/next"] = New-OZOTestResponse -Status 301 -Location "/final"
        $global:OZOTestHttp.Routes["https://b.invalid/final"] = New-OZOTestResponse -Status 200 -Body "payload"
        Save-OZOLabDownload -Uri "https://a.invalid/start" -OutFile $script:OutFile
        [System.IO.File]::ReadAllText($script:OutFile) | Should -Be "payload"
        @($global:OZOTestHttp.Requested) | Should -Be @("https://a.invalid/start", "https://b.invalid/next", "https://b.invalid/final")
    }
    It "regression: refuses a redirect to <Case>, and writes no file" -ForEach @(
        @{ Case = "http"; Location = "http://b.invalid/iso" }
        @{ Case = "ftp"; Location = "ftp://b.invalid/iso" }
    ) {
        $global:OZOTestHttp.Routes["https://a.invalid/start"] = New-OZOTestResponse -Status 302 -Location $Location
        $global:OZOTestHttp.Routes[([Uri]$Location).AbsoluteUri] = New-OZOTestResponse -Status 200 -Body "tampered"
        { Save-OZOLabDownload -Uri "https://a.invalid/start" -OutFile $script:OutFile } | Should -Throw -ExpectedMessage ("*Refusing to download from '" + $Location + "', because it isn't an https address.*")
        @($global:OZOTestHttp.Requested) | Should -Be @("https://a.invalid/start")
        Test-Path -LiteralPath $script:OutFile | Should -BeFalse
    }
    It "refuses an http address given at the start, without a request" {
        { Save-OZOLabDownload -Uri "http://a.invalid/start" -OutFile $script:OutFile } | Should -Throw -ExpectedMessage "*isn't an https address*"
        $global:OZOTestHttp.Requested.Count | Should -Be 0
    }
    It "stops after 10 redirects" {
        $global:OZOTestHttp.Routes["https://a.invalid/loop"] = New-OZOTestResponse -Status 307 -Location "https://a.invalid/loop"
        { Save-OZOLabDownload -Uri "https://a.invalid/loop" -OutFile $script:OutFile } | Should -Throw -ExpectedMessage "*Too many redirects*"
        $global:OZOTestHttp.Requested.Count | Should -Be 11
    }
    It "throws on an HTTP error at the end of the redirects" {
        $global:OZOTestHttp.Routes["https://a.invalid/start"] = New-OZOTestResponse -Status 302 -Location "https://a.invalid/gone"
        $global:OZOTestHttp.Routes["https://a.invalid/gone"] = New-OZOTestResponse -Status 404
        { Save-OZOLabDownload -Uri "https://a.invalid/start" -OutFile $script:OutFile } | Should -Throw -ExpectedMessage "*HTTP 404*"
    }
}

Describe "New-OZOLabHttpClient" {
    It "regression: turns off the handler's automatic redirects, so Save-OZOLabDownload checks every hop" {
        $global:OZOTestHandler = [PSCustomObject]@{ AllowAutoRedirect = $true }
        Mock -CommandName New-Object -ParameterFilter { $TypeName -eq "System.Net.Http.HttpClientHandler" } -MockWith { $global:OZOTestHandler }
        Mock -CommandName New-Object -ParameterFilter { $TypeName -eq "System.Net.Http.HttpClient" } -MockWith {
            $UserAgent = [PSCustomObject]@{}
            $UserAgent | Add-Member -MemberType ScriptMethod -Name ParseAdd -Value { Param ($Value) $null = $Value }
            [PSCustomObject]@{ Timeout = $null; DefaultRequestHeaders = [PSCustomObject]@{ UserAgent = $UserAgent }; Handler = @($ArgumentList)[0] }
        }
        $Client = New-OZOLabHttpClient
        $global:OZOTestHandler.AllowAutoRedirect | Should -BeFalse
        [Object]::ReferenceEquals($Client.Handler, $global:OZOTestHandler) | Should -BeTrue
        Remove-Variable -Name OZOTestHandler -Scope Global
    }
    It "creates a real client on this edition of PowerShell" {
        $Client = New-OZOLabHttpClient
        $Client.GetType().FullName | Should -Be "System.Net.Http.HttpClient"
        $Client.Timeout | Should -Be ([System.Threading.Timeout]::InfiniteTimeSpan)
        $Client.Dispose()
    }
}
