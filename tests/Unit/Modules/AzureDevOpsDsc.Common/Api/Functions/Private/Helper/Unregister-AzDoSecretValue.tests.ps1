$currentFile = $MyInvocation.MyCommand.Path

Describe 'Unregister-AzDoSecretValue' -Tag 'Unit', 'Helper', 'Security' {

    BeforeAll {

        if ($null -eq $currentFile) {
            $currentFile = Join-Path -Path $PSScriptRoot -ChildPath 'Unregister-AzDoSecretValue.tests.ps1'
        }

        $files = Get-FunctionItem (Find-MockedFunctions -TestFilePath $currentFile)
        ForEach ($file in $files) {
            . $file.FullName
        }
        . (Get-FunctionItem 'Register-AzDoSecretValue.ps1').FullName
        . (Get-FunctionItem 'Unregister-AzDoSecretValue.ps1').FullName
        . (Get-FunctionItem 'Protect-AzDoSecretString.ps1').FullName
    }

    BeforeEach {
        $script:AzDoKnownSecretValues    = $null
        $script:AzDoKnownSecretValueList = $null
    }

    AfterAll {
        $script:AzDoKnownSecretValues    = $null
        $script:AzDoKnownSecretValueList = $null
    }

    It 'Removes every form Register-AzDoSecretValue added' {
        $secret = 'pa"ss\word &more'
        Register-AzDoSecretValue -Value $secret
        $script:AzDoKnownSecretValues.Count | Should -Be 3

        Unregister-AzDoSecretValue -Value $secret

        $script:AzDoKnownSecretValues.Count | Should -Be 0
        @($script:AzDoKnownSecretValueList).Count | Should -Be 0
    }

    It 'Stops redacting the value once it is unregistered' {
        Register-AzDoSecretValue -Value 'expired-token-shapeless'
        Protect-AzDoSecretString -InputString 'x expired-token-shapeless y' | Should -BeExactly 'x <redacted> y'

        Unregister-AzDoSecretValue -Value 'expired-token-shapeless'

        Protect-AzDoSecretString -InputString 'x expired-token-shapeless y' | Should -BeExactly 'x expired-token-shapeless y'
    }

    It 'Leaves other registered values in place' {
        Register-AzDoSecretValue -Value 'first-shapeless-value'
        Register-AzDoSecretValue -Value 'second-shapeless-value'

        Unregister-AzDoSecretValue -Value 'first-shapeless-value'

        $script:AzDoKnownSecretValues.Contains('first-shapeless-value')  | Should -BeFalse
        $script:AzDoKnownSecretValues.Contains('second-shapeless-value') | Should -BeTrue
        $script:AzDoKnownSecretValueList | Should -Contain 'second-shapeless-value'
        $script:AzDoKnownSecretValueList | Should -Not -Contain 'first-shapeless-value'
    }

    It 'Accepts a SecureString' {
        Register-AzDoSecretValue -Value 'secure-shapeless-value'

        Unregister-AzDoSecretValue -Value (ConvertTo-SecureString -String 'secure-shapeless-value' -AsPlainText -Force)

        $script:AzDoKnownSecretValues.Count | Should -Be 0
    }

    It 'Does nothing when nothing was registered, or for null and empty input' {
        { Unregister-AzDoSecretValue -Value 'never-registered-value' } | Should -Not -Throw
        $script:AzDoKnownSecretValues | Should -BeNullOrEmpty

        Register-AzDoSecretValue -Value 'kept-shapeless-value'
        { Unregister-AzDoSecretValue -Value $null } | Should -Not -Throw
        { Unregister-AzDoSecretValue -Value '' }    | Should -Not -Throw
        { Unregister-AzDoSecretValue -Value 42 }    | Should -Not -Throw
        $script:AzDoKnownSecretValues.Contains('kept-shapeless-value') | Should -BeTrue
    }
}
