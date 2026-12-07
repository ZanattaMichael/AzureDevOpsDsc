$currentFile = $MyInvocation.MyCommand.Path

Describe 'Invoke-AzDoSecretGarbageCollection' -Tag 'Unit', 'Helper', 'Security' {

    BeforeAll {

        if ($null -eq $currentFile) {
            $currentFile = Join-Path -Path $PSScriptRoot -ChildPath 'Invoke-AzDoSecretGarbageCollection.tests.ps1'
        }

        $files = Get-FunctionItem (Find-MockedFunctions -TestFilePath $currentFile)
        ForEach ($file in $files) {
            . $file.FullName
        }
        . (Get-FunctionItem 'Invoke-AzDoSecretGarbageCollection.ps1').FullName

        $script:savedSetting = $env:AZDODSC_DISABLE_SECRET_GC
    }

    AfterEach {
        $env:AZDODSC_DISABLE_SECRET_GC = $script:savedSetting
    }

    It 'Runs a full collection of the highest generation' {
        $env:AZDODSC_DISABLE_SECRET_GC = $null
        $before = [System.GC]::CollectionCount([System.GC]::MaxGeneration)

        Invoke-AzDoSecretGarbageCollection

        [System.GC]::CollectionCount([System.GC]::MaxGeneration) | Should -BeGreaterThan $before
    }

    It 'Reclaims an object that is no longer referenced' {
        $env:AZDODSC_DISABLE_SECRET_GC = $null
        $reference = & {
            $plain = 'parsed-' + [Guid]::NewGuid().ToString('N')
            [System.WeakReference]::new($plain)
        }

        Invoke-AzDoSecretGarbageCollection

        $reference.IsAlive | Should -BeFalse
    }

    It 'Writes nothing to the output stream' {
        $env:AZDODSC_DISABLE_SECRET_GC = $null
        @(Invoke-AzDoSecretGarbageCollection).Count | Should -Be 0
    }

    It "Does not collect when AZDODSC_DISABLE_SECRET_GC is '<Value>'" -TestCases @(
        @{ Value = 'true' }
        @{ Value = '1' }
    ) {
        param ($Value)
        $env:AZDODSC_DISABLE_SECRET_GC = $Value
        $before = [System.GC]::CollectionCount([System.GC]::MaxGeneration)

        Invoke-AzDoSecretGarbageCollection

        [System.GC]::CollectionCount([System.GC]::MaxGeneration) | Should -Be $before
    }
}
