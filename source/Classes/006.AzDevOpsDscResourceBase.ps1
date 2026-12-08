<#
    .SYNOPSIS
        Defines a base class from which other AzureDevOps DSC resources inherit from.
#>
class AzDevOpsDscResourceBase : AzDevOpsApiDscResourceBase
{
    [DscProperty()]
    [Ensure]
    $Ensure

    [DscProperty(NotConfigurable)]
    [Alias('result')]
    [HashTable]$LookupResult

    hidden Construct()
    {
        Import-Module AzureDevOpsDsc.Common -ArgumentList @($true)

        # Ensure that $ENV:AZDODSC_CACHE_DIRECTORY is set. If not, throw an error.
        if (-not($ENV:AZDODSC_CACHE_DIRECTORY))
        {
            Write-Verbose "[AzDevOpsDscResourceBase] The Environment Variable 'AZDODSC_CACHE_DIRECTORY' is not set."
            Throw "[AzDevOpsDscResourceBase] The Environment Variable 'AZDODSC_CACHE_DIRECTORY' is not set. Please set the Environment Variable 'AZDODSC_CACHE_DIRECTORY' to the Cache Directory."
        }

        # Attempt to import the ModuleSettings.clixml file. If it does not exist, throw an error.
        $moduleSettingsPath = Join-Path -Path $ENV:AZDODSC_CACHE_DIRECTORY -ChildPath "ModuleSettings.clixml"
        Write-Verbose "[AzDevOpsDscResourceBase] Looking for ModuleSettings.clixml at path: $moduleSettingsPath"

        # Check if the ModuleSettings.clixml file exists in the Cache Directory. If not, throw an error.
        if (-not(Test-Path -Path $moduleSettingsPath))
        {
            Throw "[AzDevOpsDscResourceBase] The ModuleSettings.clixml file does not exist in the Cache Directory. Please ensure that the file exists."
        }

        Write-Verbose "[AzDevOpsDscResourceBase] Found ModuleSettings.clixml file."

        # The file decides which credential is used, so it is only read from a directory no other
        # account could have written to.
        Assert-AzDoCachePathIsPrivate

        # Import the ModuleSettings.clixml file
        $objectSettings = Import-Clixml -LiteralPath $moduleSettingsPath
        Write-Verbose "[AzDevOpsDscResourceBase] Successfully imported ModuleSettings.clixml."

        #
        # Import the Token information from the Cache Directory

        $organizationName = $objectSettings.OrganizationName
        $tokenObject = $objectSettings.Token

        Write-Verbose "[AzDevOpsDscResourceBase] Token type: $($tokenObject.tokenType)"

        # Keep the token this session already holds when it is still good. Restoring one costs a
        # request to the identity endpoint or to Microsoft Entra ID, or a new 'az' process, and it
        # was paid by every instance constructed - once per exported instance during an export.
        if ($this.CanReuseAuthenticationToken($organizationName, $tokenObject))
        {
            Write-Verbose "[AzDevOpsDscResourceBase] Reusing the unexpired authentication token already held by this session."
            return
        }

        #
        # Determine the type of Token

        switch ($tokenObject.tokenType.ToString())
        {

            # If the Token is empty
            { [String]::IsNullOrEmpty($_) } {
                Write-Verbose "[AzDevOpsDscResourceBase] Token type is null or empty."
                Throw "[AzDevOpsDscResourceBase] The Token information does not exist in the Cache Directory. Please ensure that the Token information exists."
            }
            # If the Token is a Personal Access Token
            { $_ -eq 'PersonalAccessToken' } {
                Write-Verbose "[AzDevOpsDscResourceBase] Token type is Personal Access Token."
                $access_token = $tokenObject.access_token
                if ($null -eq $access_token)
                {
                    Throw "[AzDevOpsDscResourceBase] The Token information does not exist in the Cache Directory. Please ensure that the Token information exists."
                }
                New-AzDoAuthenticationProvider -OrganizationName $organizationName -SecureStringPersonalAccessToken $access_token -isResource -NoVerify
            }
            # If the Token is a Managed Identity Token
            { $_ -eq 'ManagedIdentity' } {
                Write-Verbose "[AzDevOpsDscResourceBase] Token type is Managed Identity."
                New-AzDoAuthenticationProvider -OrganizationName $organizationName -useManagedIdentity -isResource -NoVerify
            }
            # If the Token is a Service Principal Token (client secret)
            { $_ -eq 'ServicePrincipal' } {
                Write-Verbose "[AzDevOpsDscResourceBase] Token type is Service Principal."
                New-AzDoAuthenticationProvider `
                    -OrganizationName $organizationName `
                    -TenantId $tokenObject.tenantId `
                    -ClientId $tokenObject.clientId `
                    -SecureStringClientSecret ([SecureString]$tokenObject.clientSecret) `
                    -isResource -NoVerify
            }
            # If the Token is a Certificate Token (service principal with cert)
            { $_ -eq 'Certificate' } {
                Write-Verbose "[AzDevOpsDscResourceBase] Token type is Certificate."
                if (-not [String]::IsNullOrEmpty($tokenObject.certificateThumbprint))
                {
                    New-AzDoAuthenticationProvider `
                        -OrganizationName $organizationName `
                        -TenantId $tokenObject.tenantId `
                        -ClientId $tokenObject.clientId `
                        -CertificateThumbprint $tokenObject.certificateThumbprint `
                        -isResource -NoVerify
                }
                else
                {
                    New-AzDoAuthenticationProvider `
                        -OrganizationName $organizationName `
                        -TenantId $tokenObject.tenantId `
                        -ClientId $tokenObject.clientId `
                        -CertificatePath $tokenObject.certificatePath `
                        -CertificatePassword ([SecureString]$tokenObject.certificatePassword) `
                        -isResource -NoVerify
                }
            }
            # If the Token is an Azure CLI Token
            { $_ -eq 'AzureCLI' } {
                Write-Verbose "[AzDevOpsDscResourceBase] Token type is Azure CLI."
                New-AzDoAuthenticationProvider -OrganizationName $organizationName -useAzureCLI -isResource -NoVerify
            }
            # If the Token is a Workload Identity Federation Token
            { $_ -eq 'WorkloadIdentityFederation' } {
                Write-Verbose "[AzDevOpsDscResourceBase] Token type is Workload Identity Federation (source: $($tokenObject.federatedTokenSource))."

                switch ($tokenObject.federatedTokenSource)
                {
                    'File' {
                        New-AzDoAuthenticationProvider `
                            -OrganizationName $organizationName `
                            -TenantId $tokenObject.tenantId `
                            -ClientId $tokenObject.clientId `
                            -FederatedTokenFile $tokenObject.federatedTokenFile `
                            -isResource -NoVerify
                    }
                    'GitHubActions' {
                        New-AzDoAuthenticationProvider `
                            -OrganizationName $organizationName `
                            -TenantId $tokenObject.tenantId `
                            -ClientId $tokenObject.clientId `
                            -useGitHubActionsOIDC `
                            -isResource -NoVerify
                    }
                    default {
                        # 'Manual' (or unknown) sources cannot be re-acquired without caller
                        # involvement - reconstruct the previously-acquired token as-is instead of
                        # re-authenticating. If it has since expired, Add-AuthenticationHTTPHeader's
                        # later refresh attempt will throw a clear, actionable error.
                        Write-Verbose "[AzDevOpsDscResourceBase] Federated token source '$($tokenObject.federatedTokenSource)' cannot be refreshed automatically; restoring the existing token as-is."

                        $access_token = $tokenObject.access_token
                        if ($null -eq $access_token)
                        {
                            Throw "[AzDevOpsDscResourceBase] The Token information does not exist in the Cache Directory. Please ensure that the Token information exists."
                        }

                        $epochStart    = [datetime]::new(1970, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)
                        $expiresOnUnix = [long]($tokenObject.expires_on.ToUniversalTime() - $epochStart).TotalSeconds
                        # AzureDevOpsDsc.Common is imported at the top of Construct(), so its
                        # private helper is reachable here.
                        $plainToken    = ConvertFrom-AzDoSecureString -SecureString $access_token

                        $tokenData = [PSCustomObject]@{
                            access_token = $plainToken
                            expires_on   = $expiresOnUnix
                            expires_in   = [int]$tokenObject.expires_in
                            resource     = [string]$tokenObject.resource
                            token_type   = [string]$tokenObject.token_type
                        }

                        $Global:DSCAZDO_AuthenticationToken = New-WorkloadIdentityFederationToken `
                            -TokenObj $tokenData `
                            -TenantId $tokenObject.tenantId `
                            -ClientId $tokenObject.clientId `
                            -FederatedTokenSource $tokenObject.federatedTokenSource `
                            -FederatedTokenFile $tokenObject.federatedTokenFile
                        $Global:DSCAZDO_OrganizationName = $organizationName
                        # The token object holds it as a SecureString now. The first request
                        # forces a garbage collection (Add-AuthenticationHTTPHeader), so drop the
                        # plaintext here for it to be reclaimed.
                        $plainToken = $null
                        $tokenData  = $null
                    }
                }
            }
            # Default
            default {
                Write-Verbose "[AzDevOpsDscResourceBase] Unknown token type."
                Throw "[AzDevOpsDscResourceBase] The Token information does not exist in the Cache Directory. Please ensure that the Token information exists."
            }

        }

        # Cache objects are not initialized here. Get-CacheObject imports a cache on first use, so a
        # resource only pays for the caches it reads instead of every cache on every new().

    }

    <#
        .NOTES
            Tests whether $Global:DSCAZDO_AuthenticationToken can be kept instead of restoring the
            authentication from ModuleSettings.clixml again. It can when it was issued for the
            organization and identity the settings describe and has not expired. The token's
            value is never read.

            A personal access token is never kept: restoring one makes no request, and the
            settings file is then always what decides which token is used.
    #>
    hidden [System.Boolean]CanReuseAuthenticationToken([System.String]$OrganizationName, [System.Object]$TokenSettings)
    {
        $currentToken = $Global:DSCAZDO_AuthenticationToken

        if (($null -eq $currentToken) -or ($null -eq $TokenSettings) -or ($null -eq $TokenSettings.tokenType))
        {
            return $false
        }

        # The session has to be working against the organization the settings name.
        if ([System.String]::IsNullOrEmpty($OrganizationName) -or
            ([System.String]$Global:DSCAZDO_OrganizationName -ne $OrganizationName))
        {
            return $false
        }

        # tokenType is an enum on the live token and a string (or a deserialized enum) in the settings.
        [System.String]$currentTokenType = $currentToken.tokenType
        if ([System.String]::IsNullOrEmpty($currentTokenType) -or
            ($currentTokenType -ne $TokenSettings.tokenType.ToString()))
        {
            return $false
        }

        if ($currentTokenType -in @('ServicePrincipal', 'Certificate', 'WorkloadIdentityFederation'))
        {
            # These are issued to an application, so it has to be the same one.
            if (([System.String]$currentToken.tenantId -ne [System.String]$TokenSettings.tenantId) -or
                ([System.String]$currentToken.clientId -ne [System.String]$TokenSettings.clientId))
            {
                return $false
            }
        }
        elseif ($currentTokenType -notin @('ManagedIdentity', 'AzureCLI'))
        {
            # A personal access token, or a type this method does not know.
            return $false
        }

        try
        {
            return (-not $currentToken.isExpired())
        }
        catch
        {
            # Not a token that can report its expiry, so restore it the usual way.
            return $false
        }
    }

    hidden [Hashtable]GetDscCurrentStateObjectGetParameters()
    {
        # Setup a default set of parameters to pass into the resource/object's 'Get' method
        $getParameters = @{
            "$($this.GetResourceKeyPropertyName())" = $this.GetResourceKey()
        }

        # Append all other properties to the hashtable
        $this.GetDscResourcePropertyNames() | ForEach-Object {
            $getParameters."$_" = $this."$_"
        }

        # If there is an available 'ResourceId' value, add it to the parameters/hashtable
        if (![System.String]::IsNullOrWhiteSpace($this.GetResourceId()))
        {
            $getParameters."$($this.GetResourceIdPropertyName())" = $this.GetResourceId()
        }

        return $getParameters
    }

    hidden [PsObject]GetDscCurrentStateResourceObject([Hashtable]$GetParameters)
    {
        # Obtain the 'Get' function name for the object, then invoke it
        $thisResourceGetFunctionName = $this.GetResourceFunctionName(([RequiredAction]::Get))
        return $(& $thisResourceGetFunctionName @GetParameters)
    }

    hidden [HashTable]GetDscCurrentStateObject()
    {
        # Declare the result hashtable
        $props = @{}

        $getParameters      = $this.GetDscCurrentStateObjectGetParameters()

        # Add all properties from the current object to the hashtable
        $getParameters.Keys | ForEach-Object {
            $props."$_" = $this."$_"
        }

        $props.LookupResult = $this.GetDscCurrentStateResourceObject($getParameters)
        $props.Ensure       = $(
            if ($null -eq $props.LookupResult.Ensure) { [Ensure]::Absent }
            else { $props.LookupResult.Ensure }
        )
        $props.LookupResult.Ensure

        return $props

    }


    hidden [Hashtable]GetDscCurrentStateProperties()
    {
        # Obtain 'CurrentStateResourceObject' and pass into overidden function of inheriting class
        return $this.GetDscCurrentStateProperties($this.GetDscCurrentStateObject())
    }

    # This method must be overidden by inheriting class(es)
    hidden [Hashtable]GetDscCurrentStateProperties([PSCustomObject]$CurrentResourceObject)
    {
        # Obtain the type of $this object. Throw an exception if this is being called from the base class method.
        $thisType = $this.GetType()
        if ($thisType -eq [AzDevOpsDscResourceBase])
        {
            $errorMessage = "Method 'GetCurrentState()' in '$($thisType.Name)' must be overidden and called by an inheriting class."
            New-InvalidOperationException -Message $errorMessage
        }
        return $null
    }

    hidden [Object[]]FindEnumValuesForInteger([System.Type]$EnumType, [Int32]$Value)
    {
        [System.Collections.ArrayList]$enumValues = @()

        [System.Array]$enumValues = [System.Enum]::GetValues($EnumType)

        [System.Collections.ArrayList]$matchingEnumValues = @()

        $enumValues | ForEach-Object {
            if ($Value -band $_ -eq $_)
            {
                $matchingEnumValues.Add($_)
            }
        }

        return $matchingEnumValues.ToArray()
    }

    hidden [Hashtable]GetDscDesiredStateProperties()
    {
        [Hashtable]$dscDesiredStateProperties = @{}

        # Obtain all DSC-related properties, and add them and their values to the hashtable output
        $this.GetDscResourcePropertyNames() | ForEach-Object {
                $dscDesiredStateProperties."$_" = $this."$_"
            }

        return $dscDesiredStateProperties
    }


    hidden [RequiredAction]GetDscRequiredAction()
    {
        return $this.GetDscRequiredAction($this.GetDscCurrentStateProperties())
    }

    # Takes the current state already read, so a caller that also needs it (SetToDesiredState) runs
    # the resource's Get function once rather than once per use.
    hidden [RequiredAction]GetDscRequiredAction([Hashtable]$currentProperties)
    {
        # Initialize required action as None
        $dscRequiredAction = [RequiredAction]::None

        # Retrieve desired properties
        [Hashtable]$desiredProperties = $this.GetDscDesiredStateProperties()

        # Retrieve property names
        [System.String[]]$dscPropertyNamesWithNoSetSupport = $this.GetDscResourcePropertyNamesWithNoSetSupport()
        [System.String[]]$dscPropertyNamesToCompare = $this.GetDscResourcePropertyNames()

        switch ($desiredProperties.Ensure)
        {
            ([Ensure]::Present) {

                Write-Verbose "Desired state is Present."

                switch ($currentProperties.LookupResult.Status)
                {
                    ([DSCGetSummaryState]::NotFound) {
                        $dscRequiredAction = [RequiredAction]::New
                        Write-Verbose "Resource not found. Setting action to New."
                    }([DSCGetSummaryState]::Changed) {
                        $dscRequiredAction = [RequiredAction]::Set
                        Write-Verbose "Resource Changed. Setting action to Set."
                    }([DSCGetSummaryState]::Renamed) {
                        $dscRequiredAction = [RequiredAction]::Set
                        Write-Verbose "Resource Renamed. Setting action to Set."
                    }([DSCGetSummaryState]::Missing) {
                        $dscRequiredAction = [RequiredAction]::Remove
                        Write-Verbose "Resource missing. Setting action to Remove."
                    }([DSCGetSummaryState]::Unchanged) {
                        $dscRequiredAction = [RequiredAction]::None
                        Write-Verbose "Resource Not Changed. Setting action to None."
                    }([DSCGetSummaryState]::Error) {
                        $dscRequiredAction = [RequiredAction]::Set
                        Write-Verbose "Resource lookup returned Error. Setting action to Set."
                    }
                    default {
                        $errorMessage = "Could not obtain a valid 'LookupResult.Status' value within '$($this.GetResourceName())' Test() function. Value was '$($currentProperties.LookupResult.Status)'"
                        Write-Verbose $errorMessage
                        throw (New-InvalidOperationException -Message $errorMessage)
                    }
                }

                Write-Verbose "DscActionRequired='$dscRequiredAction'"
                return $dscRequiredAction

            }

            ([Ensure]::Absent) {

                Write-Verbose "Desired state is Absent."

                $dscRequiredAction = $(

                    if ($currentProperties.LookupResult.Status -eq [DSCGetSummaryState]::NotFound)
                    {
                        [RequiredAction]::None
                    } elseif ($currentProperties.LookupResult.Status -eq [DSCGetSummaryState]::Unchanged)
                    {
                        # Resource exists (Unchanged) but desired state is Absent - remove it.
                        [RequiredAction]::Remove
                    } else
                    {
                        [RequiredAction]::Remove
                    }

                )

                return $dscRequiredAction
            }

            default {
                $errorMessage = "Could not obtain a valid 'Ensure' value within '$($this.GetResourceName())' Test() function. Value was '$($desiredProperties.Ensure)'."
                Write-Verbose $errorMessage
                throw (New-InvalidOperationException -Message $errorMessage)
            }
        }

        return $dscRequiredAction

    }

    hidden [Hashtable]GetDesiredStateParameters([Hashtable]$CurrentStateProperties, [Hashtable]$DesiredStateProperties, [RequiredAction]$RequiredAction)
    {
        [Hashtable]$desiredStateParameters = $DesiredStateProperties
        [System.String]$IdPropertyName = $this.GetResourceIdPropertyName()

        # If actions required are 'None' or 'Error', return a $null value
        if ($RequiredAction -in @([RequiredAction]::None, [RequiredAction]::Error))
        {
            return $null
        }
        # If the desired state/action is to remove the resource, generate/return a minimal set of parameters required to remove the resource
        elseif ($RequiredAction -eq [RequiredAction]::Remove)
        {

            return $desiredStateParameters

        }
        # If the desired state/action is to add/new or update/set  the resource, start with the values in the $DesiredStateProperties variable, and amend
        elseif ($RequiredAction -in @([RequiredAction]::New, [RequiredAction]::Set))
        {

            # Set $desiredParameters."$IdPropertyName" to $CurrentStateProperties."$IdPropertyName" if it's known and can be recovered from existing resource
            if ([System.String]::IsNullOrWhiteSpace($desiredStateParameters."$IdPropertyName") -and
                ![System.String]::IsNullOrWhiteSpace($CurrentStateProperties."$IdPropertyName"))
            {
                $desiredStateParameters."$IdPropertyName" = $CurrentStateProperties."$IdPropertyName"
            }
            # Alternatively, if $desiredParameters."$IdPropertyName" is null/empty, remove the key (as we don't want to pass an empty/null parameter)
            elseif ([System.String]::IsNullOrWhiteSpace($desiredStateParameters."$IdPropertyName"))
            {
                $desiredStateParameters.Remove($IdPropertyName)
            }

            # Do not need/want this passing as a parameter (the action taken will determine the desired state)
            $desiredStateParameters.Remove('Ensure')

            # Add this to 'Force' subsequent function call
            $desiredStateParameters.Force = $true

            # Some DSC properties are only supported for 'New' and 'Remove' actions, but not 'Set' ones (these need to be removed)
            [System.String[]]$unsupportedForSetPropertyNames = $this.GetDscResourcePropertyNamesWithNoSetSupport()

            if ($RequiredAction -eq [RequiredAction]::Set -and
                $unsupportedForSetPropertyNames.Count -gt 0)
            {
                $unsupportedForSetPropertyNames | ForEach-Object {
                    $desiredStateParameters.Remove($_)
                }
            }

        }
        else
        {
            $errorMessage = "A required action of '$RequiredAction' has not been catered for in GetDesiredStateParameters() method."
            New-InvalidOperationException -Message $errorMessage
        }


        return $desiredStateParameters
    }


    hidden [System.Boolean]TestDesiredState()
    {
        return ($this.GetDscRequiredAction() -eq [RequiredAction]::None)
    }

    [System.Boolean] Test()
    {
        # TestDesiredState() will throw an exception in certain expected circumstances. Return $false if this occurs.
        try
        {
            return $this.TestDesiredState()
        }
        catch
        {
            return $false
        }
    }


    # Override in a resource whose API is eventually consistent and needs time after a write before
    # the change is readable. Most are read-your-writes, so the default is no wait.
    [Int32]GetPostSetWaitTimeMs()
    {
        return 0
    }

    [void] SetToDesiredState()
    {
        # Read the current state once and use it both to choose the action and to build its parameters.
        [Hashtable]$dscCurrentStateProperties = $this.GetDscCurrentStateProperties()
        [RequiredAction]$dscRequiredAction = $this.GetDscRequiredAction($dscCurrentStateProperties)

        if ($dscRequiredAction -in @([RequiredAction]::'New', [RequiredAction]::'Set', [RequiredAction]::'Remove'))
        {
            $dscDesiredStateProperties = $this.GetDscDesiredStateProperties()

            $dscRequiredActionFunctionName = $this.GetResourceFunctionName($dscRequiredAction)
            $dscDesiredStateParameters = $this.GetDesiredStateParameters($dscCurrentStateProperties, $dscDesiredStateProperties, $dscRequiredAction)

            # Set the lookup properties on the desired state object. Since it will be used to set the resource.
            if ($null -ne $dscCurrentStateProperties.LookupResult)
            {
                $dscDesiredStateParameters.LookupResult = $dscCurrentStateProperties.LookupResult
            }

            & $dscRequiredActionFunctionName @dscDesiredStateParameters | Out-Null

            $postSetWaitTimeMs = $this.GetPostSetWaitTimeMs()
            if ($postSetWaitTimeMs -gt 0)
            {
                Start-Sleep -Milliseconds $postSetWaitTimeMs
            }
        }
    }

    [void] Set()
    {
        $this.SetToDesiredState()
    }

    <#
        .NOTES
            Override in a resource that has secrets (a password, a token, a connection string)
            among its DscProperty values. Export() replaces every named property's exported value
            with a fixed placeholder via Protect-AzDoExportedSecretProperty and warns which
            resource/property it redacted, so a secret is never written into exported configuration.
            The base implementation returns an empty list: most resources have nothing to redact.
    #>
    hidden [System.String[]]GetDscResourceSecretPropertyNames()
    {
        return @()
    }

    <#
        .NOTES
            Renders a property set for a verbose log line without exposing a secret. DSC captures
            verbose output into its logs, and 'Out-String' writes a hashtable-valued property one
            level deep - which is exactly where a variable group's values, a service connection's
            'serviceprincipalkey' or a service hook's credentials live.

            One line per property, in name order:
              - a property named by GetDscResourceSecretPropertyNames() is shown as '<redacted>';
              - a hashtable (or any other property bag) is shown as its key names only, never
                its values - so LookupResult, Variables, Authorization and ConsumerInputs can be
                logged without their contents;
              - anything else is shown as its string value.
    #>
    hidden [System.String] FormatPropertiesForLog([Hashtable]$Properties)
    {
        if ($null -eq $Properties -or $Properties.Count -eq 0)
        {
            return ''
        }

        [System.String[]]$secretPropertyNames = @($this.GetDscResourceSecretPropertyNames())
        $lines = [System.Collections.Generic.List[System.String]]::new()

        foreach ($name in @($Properties.Keys | ForEach-Object { [System.String]$_ } | Sort-Object))
        {
            $value    = $Properties[$name]
            $rendered = ''

            if ($secretPropertyNames -contains $name)
            {
                $rendered = '<redacted>'
            }
            elseif ($null -eq $value)
            {
                $rendered = ''
            }
            elseif ($value -is [System.Collections.IDictionary])
            {
                $rendered = '{' + (@($value.Keys | ForEach-Object { [System.String]$_ } | Sort-Object) -join ', ') + '}'
            }
            elseif ($value -is [System.Management.Automation.PSCustomObject])
            {
                $rendered = '{' + (@($value.PSObject.Properties.Name | Sort-Object) -join ', ') + '}'
            }
            elseif ($value -is [System.Collections.IEnumerable] -and -not ($value -is [System.String]))
            {
                # A list of scalars (e.g. SharedWithProjects). A nested property bag inside it is
                # still reduced to its key names.
                $items = foreach ($item in $value)
                {
                    if ($item -is [System.Collections.IDictionary])
                    {
                        '{' + (@($item.Keys | ForEach-Object { [System.String]$_ } | Sort-Object) -join ', ') + '}'
                    }
                    elseif ($item -is [System.Management.Automation.PSCustomObject])
                    {
                        '{' + (@($item.PSObject.Properties.Name | Sort-Object) -join ', ') + '}'
                    }
                    else
                    {
                        [System.String]$item
                    }
                }
                $rendered = '[' + (@($items) -join ', ') + ']'
            }
            else
            {
                $rendered = [System.String]$value
            }

            $lines.Add(('  {0} = {1}' -f $name, $rendered))
        }

        return ($lines -join [System.Environment]::NewLine)
    }

    <#
        .SYNOPSIS
            Shared implementation behind every exporting resource's own 'static [<Class>[]] Export()'.

        .DESCRIPTION
            A static method cannot see which derived class it was called through (there is no
            '$this'), so every exporting resource class defines its own parameterless, static
            Export() method (the shape the DSC v3 PowerShell adapter's reflection-based dispatch
            requires) that immediately delegates to this one helper, passing its own type:

                static [AzDoProject[]] Export()
                {
                    return [AzDoProject[]]([AzDevOpsDscResourceBase]::ExportDscResourceInstances([AzDoProject]))
                }

            This helper:
              1. Instantiates $ResourceType once. The class constructor runs the same Construct()
                 every instance already runs, so $Global:DSCAZDO_AuthenticationToken/
                 $Global:DSCAZDO_OrganizationName and the Live* caches are initialized exactly as
                 they are for Get/New/Set/Remove - Export needs nothing else set up.
              2. Resolves 'Export-<ResourceName>' by the same naming convention
                 GetResourceFunctionName() uses for Get/New/Set/Remove, and calls it.
              3. Redacts any property the resource declares secret via
                 GetDscResourceSecretPropertyNames() before the value ever reaches a returned
                 instance.
              4. Converts each returned hashtable into a new, fully-typed instance of
                 $ResourceType (mirroring the hashtable-to-instance cast every resource's own
                 Get() already relies on), so the adapter receives real DSC resource instances
                 whose PSObject Ensure/Get-Set-able properties are shaped just like Get()'s.

            A resource with no 'Export-<ResourceName>' function fails loudly - never silently
            returns an empty list - because a caller (dsc, or a person) cannot otherwise tell "this
            organization has none of these" apart from "this resource was never wired up to export
            it".
    #>
    static [System.Object[]] ExportDscResourceInstances([System.Type]$ResourceType)
    {
        $instance = $ResourceType::new()

        [System.String]$resourceName = $instance.ResourceName
        [System.String]$exportFunctionName = "Export-$resourceName"

        $exportCommand = Get-Command -Name $exportFunctionName -ErrorAction SilentlyContinue
        if ($null -eq $exportCommand)
        {
            throw "export is not implemented for $resourceName"
        }

        [System.String[]]$secretPropertyNames = $instance.GetDscResourceSecretPropertyNames()

        $rawExportedProperties = @(& $exportFunctionName)

        [System.Collections.Generic.List[Object]]$results = [System.Collections.Generic.List[Object]]::new()
        $writeableProperties = @($ResourceType.GetProperties().Name)

        foreach ($rawProperties in $rawExportedProperties)
        {
            if ($null -eq $rawProperties)
            {
                continue
            }

            $protectedProperties = Protect-AzDoExportedSecretProperty -ResourceName $resourceName -SecretPropertyNames $secretPropertyNames -Properties $rawProperties

            $exportedInstance = $ResourceType::new()

            foreach ($propertyName in $protectedProperties.Keys)
            {
                if ($writeableProperties -contains $propertyName)
                {
                    $exportedInstance.$propertyName = $protectedProperties.$propertyName
                }
            }

            $results.Add($exportedInstance)
        }

        return $results.ToArray()
    }

}
