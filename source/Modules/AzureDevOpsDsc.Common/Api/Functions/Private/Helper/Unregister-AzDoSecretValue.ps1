<#
.SYNOPSIS
Removes a value that Register-AzDoSecretValue registered, so the registry stops holding it.

.DESCRIPTION
Register-AzDoSecretValue keeps every registered secret, in each of the forms it is redacted in, for
the life of the session. For a credential that is replaced - a managed identity or service
principal token refreshed every hour - that kept every token the process had ever used reachable in
memory, so none of them could be garbage collected.

Add-AuthenticationHTTPHeader calls this with the credential it sent last when it is about to send a
different one. The forms removed are the same three Register-AzDoSecretValue added: the value
itself, its JSON-escaped form and its URL-escaped form.

.PARAMETER Value
The secret, as a String or a SecureString. $null, an empty value and anything else are ignored.

.EXAMPLE
Unregister-AzDoSecretValue -Value $previousAccessToken
#>
function Unregister-AzDoSecretValue
{
    [CmdletBinding()]
    param
    (
        [Parameter(Position = 0, ValueFromPipeline = $true)]
        [AllowNull()]
        [AllowEmptyString()]
        $Value
    )

    process
    {
        if ($null -eq $script:AzDoKnownSecretValues)
        {
            return
        }

        if ($Value -is [System.Security.SecureString])
        {
            if ($Value.Length -eq 0) { return }
            $bstr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($Value)
            try     { $Value = [System.Runtime.InteropServices.Marshal]::PtrToStringUni($bstr) }
            finally { [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
        }

        if (($Value -isnot [System.String]) -or ($Value.Length -eq 0))
        {
            return
        }

        $forms = @(
            $Value
            (ConvertTo-Json -InputObject $Value -Compress).Trim('"')
            [System.Uri]::EscapeDataString($Value)
        )

        $removed = $false
        foreach ($form in $forms)
        {
            if ($script:AzDoKnownSecretValues.Remove($form)) { $removed = $true }
        }

        if ($removed)
        {
            $script:AzDoKnownSecretValueList = @($script:AzDoKnownSecretValues | Sort-Object -Property Length -Descending)
        }
    }
}
