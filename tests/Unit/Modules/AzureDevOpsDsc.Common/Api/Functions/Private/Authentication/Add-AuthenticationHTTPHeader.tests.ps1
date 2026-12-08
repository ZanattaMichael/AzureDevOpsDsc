$currentFile = $MyInvocation.MyCommand.Path

Describe "Add-AuthenticationHTTPHeader" -Tag "Unit", "Authentication" {

    BeforeAll {

        # Load the functions to test
        if ($null -eq $currentFile) {
            $currentFile = Join-Path -Path $PSScriptRoot -ChildPath 'Add-AuthenticationHTTPHeader.tests.ps1'
        }

        # Load the functions to test
        $files = Get-FunctionItem (Find-MockedFunctions -TestFilePath $currentFile)
        . (Get-FunctionItem 'Assert-AzDoCachePathIsPrivate.ps1').FullName
        . (Get-FunctionItem 'Test-AzDoIsWindows.ps1').FullName
        . (Get-FunctionItem 'Register-AzDoSecretValue.ps1').FullName
        . (Get-FunctionItem 'Unregister-AzDoSecretValue.ps1').FullName
        ForEach ($file in $files) {
            . $file.FullName
        }

        # Used by the managed-identity cache restore; not mocked, so load it by name.
        . (Get-FunctionItem 'ConvertFrom-AzDoSecureString.ps1').FullName

        Mock -CommandName Update-AzManagedIdentity
        Mock -CommandName Update-AzServicePrincipal
        Mock -CommandName Update-AzServicePrincipalCertificate
        Mock -CommandName Update-AzCliToken
        Mock -CommandName Update-AzWorkloadIdentityFederation
        # A real forced collection in every test would only slow the suite down.
        Mock -CommandName Invoke-AzDoSecretGarbageCollection

    }

    BeforeEach {
        # Reset the global variables before each test
        $Global:DSCAZDO_AuthenticationToken = $null
        $Global:DSCAZDO_OrganizationName = "TestOrg"
        $script:AzDoRegisteredAuthenticationSecret = $null
        $script:AzDoKnownSecretValues    = $null
        $script:AzDoKnownSecretValueList = $null
    }

    AfterAll {
        $script:AzDoRegisteredAuthenticationSecret = $null
        $script:AzDoKnownSecretValues    = $null
        $script:AzDoKnownSecretValueList = $null
    }

    It "Throws an error when the token is null" {
        $Global:DSCAZDO_AuthenticationToken = @{
            tokenType = $null
        }
        { Add-AuthenticationHTTPHeader } | Should -Throw '*The authentication token is null*'
    }

    It "Returns header for PersonalAccessToken" {
        $Global:DSCAZDO_AuthenticationToken = [PSCustomObject]@{
            tokenType = 'PersonalAccessToken'
        }
        $Global:DSCAZDO_AuthenticationToken | Add-Member -MemberType ScriptMethod -Name Get -Value { return "dummyPAT" }

        $result = Add-AuthenticationHTTPHeader
        $result | Should -Be "Authorization: Basic dummyPAT"
    }

    It "Returns header for ManagedIdentity when token is not expired" {
        $Global:DSCAZDO_AuthenticationToken = @{
            tokenType = 'ManagedIdentity'
        }
        $Global:DSCAZDO_AuthenticationToken | Add-Member -MemberType ScriptMethod -Name Get -Value { return "dummyPAT" }
        $Global:DSCAZDO_AuthenticationToken | Add-Member -MemberType ScriptMethod -Name isExpired -Value { return $false }

        $result = Add-AuthenticationHTTPHeader
        $result | Should -Be "Bearer dummyPAT"
    }

    It "Updates and returns header for ManagedIdentity when token is expired" {
        $Global:DSCAZDO_AuthenticationToken = @{
            tokenType = 'ManagedIdentity'
        }
        $Global:DSCAZDO_AuthenticationToken | Add-Member -MemberType ScriptMethod -Name Get -Value { return "dummyPAT" }
        $Global:DSCAZDO_AuthenticationToken | Add-Member -MemberType ScriptMethod -Name isExpired -Value { return $true }


        # Mock Update-AzManagedIdentity: update the global directly (as the real function does) and
        # return nothing — returning a value would leak into the caller's output stream.
        Mock -CommandName Update-AzManagedIdentity -MockWith {
            $obj = [PSCustomObject]@{ tokenType = 'ManagedIdentity' }
            $obj | Add-Member -MemberType ScriptMethod -Name Get -Value { return "newMIToken" }
            $obj | Add-Member -MemberType ScriptMethod -Name isExpired -Value { return $false }
            $Global:DSCAZDO_AuthenticationToken = $obj
        }

        $result = Add-AuthenticationHTTPHeader
        $result | Should -Be "Bearer newMIToken"
    }

    It "Returns header for ServicePrincipal when token is not expired" {
        $Global:DSCAZDO_AuthenticationToken = [PSCustomObject]@{ tokenType = 'ServicePrincipal' }
        $Global:DSCAZDO_AuthenticationToken | Add-Member -MemberType ScriptMethod -Name Get -Value { return "spToken" }
        $Global:DSCAZDO_AuthenticationToken | Add-Member -MemberType ScriptMethod -Name isExpired -Value { return $false }

        $result = Add-AuthenticationHTTPHeader
        $result | Should -Be "Bearer spToken"
    }

    It "Updates and returns header for ServicePrincipal when token is expired" {
        $Global:DSCAZDO_AuthenticationToken = [PSCustomObject]@{ tokenType = 'ServicePrincipal' }
        $Global:DSCAZDO_AuthenticationToken | Add-Member -MemberType ScriptMethod -Name Get -Value { return "spToken" }
        $Global:DSCAZDO_AuthenticationToken | Add-Member -MemberType ScriptMethod -Name isExpired -Value { return $true }

        Mock -CommandName Update-AzServicePrincipal -MockWith {
            $obj = [PSCustomObject]@{ tokenType = 'ServicePrincipal' }
            $obj | Add-Member -MemberType ScriptMethod -Name Get -Value { return "newSpToken" }
            $obj | Add-Member -MemberType ScriptMethod -Name isExpired -Value { return $false }
            return $obj
        }

        $result = Add-AuthenticationHTTPHeader
        $result | Should -Be "Bearer newSpToken"
    }

    It "Returns header for Certificate when token is not expired" {
        $Global:DSCAZDO_AuthenticationToken = [PSCustomObject]@{ tokenType = 'Certificate' }
        $Global:DSCAZDO_AuthenticationToken | Add-Member -MemberType ScriptMethod -Name Get -Value { return "certToken" }
        $Global:DSCAZDO_AuthenticationToken | Add-Member -MemberType ScriptMethod -Name isExpired -Value { return $false }

        $result = Add-AuthenticationHTTPHeader
        $result | Should -Be "Bearer certToken"
    }

    It "Updates and returns header for Certificate when token is expired" {
        $Global:DSCAZDO_AuthenticationToken = [PSCustomObject]@{ tokenType = 'Certificate' }
        $Global:DSCAZDO_AuthenticationToken | Add-Member -MemberType ScriptMethod -Name Get -Value { return "certToken" }
        $Global:DSCAZDO_AuthenticationToken | Add-Member -MemberType ScriptMethod -Name isExpired -Value { return $true }

        Mock -CommandName Update-AzServicePrincipalCertificate -MockWith {
            $obj = [PSCustomObject]@{ tokenType = 'Certificate' }
            $obj | Add-Member -MemberType ScriptMethod -Name Get -Value { return "newCertToken" }
            $obj | Add-Member -MemberType ScriptMethod -Name isExpired -Value { return $false }
            return $obj
        }

        $result = Add-AuthenticationHTTPHeader
        $result | Should -Be "Bearer newCertToken"
    }

    It "Returns header for AzureCLI when token is not expired" {
        $Global:DSCAZDO_AuthenticationToken = [PSCustomObject]@{ tokenType = 'AzureCLI' }
        $Global:DSCAZDO_AuthenticationToken | Add-Member -MemberType ScriptMethod -Name Get -Value { return "cliToken" }
        $Global:DSCAZDO_AuthenticationToken | Add-Member -MemberType ScriptMethod -Name isExpired -Value { return $false }

        $result = Add-AuthenticationHTTPHeader
        $result | Should -Be "Bearer cliToken"
    }

    It "Updates and returns header for AzureCLI when token is expired" {
        $Global:DSCAZDO_AuthenticationToken = [PSCustomObject]@{ tokenType = 'AzureCLI' }
        $Global:DSCAZDO_AuthenticationToken | Add-Member -MemberType ScriptMethod -Name Get -Value { return "cliToken" }
        $Global:DSCAZDO_AuthenticationToken | Add-Member -MemberType ScriptMethod -Name isExpired -Value { return $true }

        Mock -CommandName Update-AzCliToken -MockWith {
            $obj = [PSCustomObject]@{ tokenType = 'AzureCLI' }
            $obj | Add-Member -MemberType ScriptMethod -Name Get -Value { return "newCliToken" }
            $obj | Add-Member -MemberType ScriptMethod -Name isExpired -Value { return $false }
            return $obj
        }

        $result = Add-AuthenticationHTTPHeader
        $result | Should -Be "Bearer newCliToken"
    }

    It "Returns header for WorkloadIdentityFederation when token is not expired" {
        $Global:DSCAZDO_AuthenticationToken = [PSCustomObject]@{ tokenType = 'WorkloadIdentityFederation' }
        $Global:DSCAZDO_AuthenticationToken | Add-Member -MemberType ScriptMethod -Name Get -Value { return "wifToken" }
        $Global:DSCAZDO_AuthenticationToken | Add-Member -MemberType ScriptMethod -Name isExpired -Value { return $false }

        $result = Add-AuthenticationHTTPHeader
        $result | Should -Be "Bearer wifToken"
    }

    It "Updates and returns header for WorkloadIdentityFederation when token is expired" {
        $Global:DSCAZDO_AuthenticationToken = [PSCustomObject]@{ tokenType = 'WorkloadIdentityFederation' }
        $Global:DSCAZDO_AuthenticationToken | Add-Member -MemberType ScriptMethod -Name Get -Value { return "wifToken" }
        $Global:DSCAZDO_AuthenticationToken | Add-Member -MemberType ScriptMethod -Name isExpired -Value { return $true }

        Mock -CommandName Update-AzWorkloadIdentityFederation -MockWith {
            $obj = [PSCustomObject]@{ tokenType = 'WorkloadIdentityFederation' }
            $obj | Add-Member -MemberType ScriptMethod -Name Get -Value { return "newWifToken" }
            $obj | Add-Member -MemberType ScriptMethod -Name isExpired -Value { return $false }
            return $obj
        }

        $result = Add-AuthenticationHTTPHeader
        $result | Should -Be "Bearer newWifToken"
    }

    It "Throws an error for unsupported token type" {
        $Global:DSCAZDO_AuthenticationToken = @{
            tokenType = 'UnsupportedToken'
            Get = { return "dummyToken" }
        }
        { Add-AuthenticationHTTPHeader } | Should -Throw '*The authentication token type is not supported*'
    }

    Context 'When the credential changes (issue #144)' {

        BeforeAll {
            function New-TestToken ([String]$Value, [Bool]$Expired = $false)
            {
                $obj = [PSCustomObject]@{ tokenType = 'ManagedIdentity'; value = $Value; expired = $Expired }
                $obj | Add-Member -MemberType ScriptMethod -Name Get -Value { return $this.value }
                $obj | Add-Member -MemberType ScriptMethod -Name isExpired -Value { return $this.expired }
                return $obj
            }
        }

        It 'Registers the credential and forces one garbage collection on the first request' {
            $Global:DSCAZDO_AuthenticationToken = New-TestToken -Value 'first-access-token-value'

            $null = Add-AuthenticationHTTPHeader

            $script:AzDoKnownSecretValues.Contains('first-access-token-value') | Should -BeTrue
            $script:AzDoRegisteredAuthenticationSecret | Should -BeExactly 'first-access-token-value'
            Should -Invoke -CommandName Invoke-AzDoSecretGarbageCollection -Exactly -Times 1 -Scope It
        }

        It 'Does not collect again while the same credential is sent' {
            $Global:DSCAZDO_AuthenticationToken = New-TestToken -Value 'first-access-token-value'

            $null = Add-AuthenticationHTTPHeader
            $null = Add-AuthenticationHTTPHeader
            $null = Add-AuthenticationHTTPHeader

            Should -Invoke -CommandName Invoke-AzDoSecretGarbageCollection -Exactly -Times 1 -Scope It
        }

        It 'Unregisters the superseded token and collects again after a refresh' {
            $Global:DSCAZDO_AuthenticationToken = New-TestToken -Value 'first-access-token-value'
            $null = Add-AuthenticationHTTPHeader

            $Global:DSCAZDO_AuthenticationToken.expired = $true
            Mock -CommandName Update-AzManagedIdentity -MockWith {
                $Global:DSCAZDO_AuthenticationToken = New-TestToken -Value 'second-access-token-value'
            }

            $result = Add-AuthenticationHTTPHeader

            $result | Should -BeExactly 'Bearer second-access-token-value'
            $script:AzDoKnownSecretValues.Contains('first-access-token-value')  | Should -BeFalse
            $script:AzDoKnownSecretValues.Contains('second-access-token-value') | Should -BeTrue
            $script:AzDoKnownSecretValueList | Should -Not -Contain 'first-access-token-value'
            $script:AzDoRegisteredAuthenticationSecret | Should -BeExactly 'second-access-token-value'
            Should -Invoke -CommandName Invoke-AzDoSecretGarbageCollection -Exactly -Times 2 -Scope It
        }

        It 'Registers the credential again, without collecting, if the registry lost it' {
            $Global:DSCAZDO_AuthenticationToken = New-TestToken -Value 'first-access-token-value'
            $null = Add-AuthenticationHTTPHeader

            $script:AzDoKnownSecretValues    = $null
            $script:AzDoKnownSecretValueList = $null
            $null = Add-AuthenticationHTTPHeader

            $script:AzDoKnownSecretValues.Contains('first-access-token-value') | Should -BeTrue
            Should -Invoke -CommandName Invoke-AzDoSecretGarbageCollection -Exactly -Times 1 -Scope It
        }
    }

}
