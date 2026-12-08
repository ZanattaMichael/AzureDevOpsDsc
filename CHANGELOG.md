# Change log for AzureDevOpsDscNative

The format is based on and uses the types of changes according to [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Changed

- Documentation
  - The user guides now live in the repository, under `source/WikiSource`, and are copied
    to the wiki by the `docs` build task. They were kept only in the wiki, and had gone
    out of date: the Home and Authentication pages still showed the plain-text
    `-PersonalAccessToken` parameter that 2.0 removed. Authentication, Troubleshooting,
    FAQ, Best Practices and the pipeline runner page are rewritten for 2.0, and
    Troubleshooting now lists the module's own error messages.
  - New guides: Upgrading to 2.0, Caching, and Using the module with DSC v3.
  - The Authentication guide covers what each sign-in method needs set up in Azure
    DevOps and Microsoft Entra ID.
  - `USAGE.md` no longer lists the build modules as prerequisites, documents
    `AZDODSC_ALLOW_SHARED_CACHE_DIRECTORY`, `AZDODSC_REQUEST_TIMEOUT_SECONDS` and
    `AZDODSC_MAX_RESPONSE_PAGES`, and shows every sign-in example with a `SecureString`.
  - The `Dsc.PipelineRunner` examples match the current runner: `Invoke-DscPipelineRunner`
    no longer has `-AuthenticationType`, and its settings block is `PipelineRunnerSettings`.
    This changes the runner example on 76 resource pages.
  - Example scripts for `AzDoTestPlan`, `AzDoTestSuite`, `AzDoTestVariable`,
    `AzDoTestConfiguration`, `AzDoPipelineAuthorization`, `AzDoDeploymentGroupTarget`,
    `AzDoEnvironmentKubernetesResource` and `AzDoEnvironmentVMResource`, which had a
    reference page but no example folder, so their generated wiki pages had no examples.
  - The `about_AzureDevOpsDscNative` help topic covers getting started, authentication
    and the environment variables.
  - `CONTRIBUTING.md` has a Documentation section, and the Releasing section states the
    preview-first rule and what to do when the changelog roll-over pull request is not
    opened.

### Security

- Plain-text credentials are released from memory sooner ([issue #144](https://github.com/ZanattaMichael/AzureDevOpsDsc/issues/144)).
  - When the credential in use changes (sign-in, restore from the cache, token refresh),
    `Add-AuthenticationHTTPHeader` forces one full garbage collection. It is never forced
    per request. Set `AZDODSC_DISABLE_SECRET_GC` to `true` to turn it off.
  - The previous credential is removed from the redaction list when it is replaced.
    Every refreshed managed identity, service principal, certificate, Azure CLI and
    workload identity federation token used to stay there, in plain text, for the life
    of the process.
  - The credential is registered for redaction only when it changes, instead of on every
    request.
  - `Get-AzManagedIdentityToken` now clears the token response (`$null = $response` did
    not), and the cache restore paths clear the plain-text token once the token object is
    built.

## [2.0.0] - 2026-11-16

### Removed

- **BREAKING:** `New-AzDoAuthenticationProvider` no longer has the plain-text
  `-PersonalAccessToken` (alias `-PAT`) and `-ClientSecret` parameters, which only warned
  until now. Pass `-SecureStringPersonalAccessToken` or `-SecureStringClientSecret`, for
  example `ConvertTo-SecureString -String $env:AZDO_PAT -AsPlainText -Force` or
  `Read-Host -AsSecureString`.

- Unused code
  - Removed private functions that nothing called: `Resolve-ACLToken`,
    `New-AzDevOpsACLToken` and `Format-DescriptorType`, with their unit tests.
  - Removed `Write-Log.ps1`, `Initialize-Log.ps1` and `Flush-Log.ps1`, which
    held only commented-out code but were still read on every module import,
    and `Initalize-AzDevOpsCache.ps1`, whose function (`Initialize-Cache`) was
    never exported under that name and was not called.

### Added

- Secret references. Wherever a resource takes a secret, a configuration can give
  `@{ SecretEnvironmentVariable = 'NAME' }` or `@{ SecretName = 'Name'; SecretVault = 'Vault' }`
  (Microsoft.PowerShell.SecretManagement) instead of the secret, so it no longer has to be
  written into the configuration document or the MOF. Accepted for `AzDoVariableGroup`
  variables, values in `AzDoServiceConnection` `Authorization`, values in the
  `ConsumerInputs` of `AzDoServiceHook` and `AzDoAuditStream`, and `AzDoPipeline` variable
  values. A reference that cannot be resolved fails the resource. Literal values still
  work. See 'Keeping Secrets out of a Configuration' in `USAGE.md`.

- CI
  - `Create Tag` workflow (`.github/workflows/create-tag.yml`), run manually from the
    Actions tab. It creates and pushes an annotated version tag on `main` (or a given
    branch or commit contained in `main`). The tag is either supplied (`vX.Y.Z` or
    `vX.Y.Z-<prerelease>`) or derived by bumping the patch, minor or major part of the
    highest existing `vX.Y.Z` tag. An existing tag is never moved. Because a tag pushed
    with `GITHUB_TOKEN` does not trigger other workflows, creating a tag this way does
    not cut a release unless the `publish` option is ticked, which dispatches the
    Publish workflow on the new tag.
  - `Publish Wiki Guides` workflow (`.github/workflows/publish-wiki-guides.yml`), which
    makes the repository the authoritative source for the wiki guides under
    `source/WikiSource`. A change to a guide on `main` is pushed to the GitHub wiki
    straight away, a guide deleted from the repository is deleted from the wiki, and a
    guide edited directly in the wiki is put back as it is in the repository. On a pull
    request it only reports what would change. The release workflow still publishes the
    whole wiki, including the generated resource pages.

### Changed

- **BREAKING:** credential storage
  - `New-AzDoAuthenticationProvider` fails, and writes no credential, when it cannot
    restrict the permissions of `AZDODSC_CACHE_DIRECTORY` or `ModuleSettings.clixml`. It
    used to warn and write the credential anyway.
  - On Linux and macOS, `ModuleSettings.clixml` is only read when the cache directory is
    owned by the current account (or root) and has no group or other permissions. A
    directory that fails the check stops the run with the fix (`chmod 700`). Set
    `AZDODSC_ALLOW_SHARED_CACHE_DIRECTORY=1` to get a warning instead, for a mounted
    volume whose permissions cannot be changed.
  - `ModuleSettings.clixml` no longer holds the access token for service principal,
    certificate, Azure CLI and file or GitHub Actions workload identity sign-in: restoring
    any of them already requested a new token. A managed identity access token is kept on
    Windows, where the file is DPAPI-encrypted, and no longer written on Linux and macOS,
    where a later session asks the identity endpoint again. A personal access token and a
    manually supplied federated token are stored as before, since nothing else can
    reproduce them.

- Build
  - `Resolve-Dependency.psd1` pins `PSResourceGetVersion` to `1.2.0`. It was
    unset, so the bootstrap downloaded the newest PSResourceGet on every run,
    and with `1.3.1` the first `Save-PSResource` fails with `Response returned
    status code package: Not Found`, which stopped the build and unit test
    workflows before any module code ran.
- Performance
  - Cache lookups are about three times faster. `Get-CacheObject` reads the
    cache variable once instead of twice and no longer builds a directory path
    it never used, `Get-CacheKeyIndex` no longer walks the whole cache while
    binding its parameter, and `Get-CacheObject`, `Add-CacheItem`,
    `Remove-CacheItem` and `Get-CacheKeyIndex` only call `Write-Verbose` when
    verbose output is on or `AZDO_VERBOSELOGGING_FILEPATH` is set. With a
    5,000-item cache, 1,000 `Get-CacheItem` calls take about 0.55 s instead
    of 2 s, and filling a 5,000-item cache with `Add-CacheItem` takes about
    2 s instead of 3.5 s.
  - `Add-CacheItem` replaces an existing key through the key index instead of
    scanning the whole cache: 1,000 replacements in a 5,000-item cache take
    about 1 s instead of 3.7 s.
  - `Refresh-CacheObject` no longer reads a cache file back in when the cache
    in memory is exactly what this session last wrote to, or read from, that
    file. `New-` and `Set-` functions export a cache and then refresh it, so
    each one read back the file it had just written. `Export-CacheObject`,
    `Set-CacheObject` and `Import-CacheObject` record the file's last write
    time and length with the items involved (new private helpers
    `Set-CacheFileStamp` and `Test-CacheFileStamp`); a file changed by another
    process, or a cache changed in memory since, is reloaded as before. For a
    5,000-item cache this saves about 150 ms per `New-`/`Set-` call. Within
    the same session the cached values are then the objects that were added,
    not copies that have been through `Export-Clixml` and `Import-Clixml`.
    `CONTRIBUTING.md` and `CLAUDE.md` describe this and the verbose guard.
  - `Find-Identity` scans the group, user and service-principal caches with a
    plain loop instead of invoking a filter scriptblock for every cached
    identity. It runs once per ACE, so this is the largest part of formatting
    an ACL: with 2,000 identities in each cache a lookup takes about a third of
    the time it did. What it returns, and what it warns about, is unchanged.
  - `ConvertTo-FormattedACL` resolves each ACE descriptor once per call rather
    than once per ACE. A namespace holds far more ACEs than distinct identities,
    so formatting 300 ACLs that share 20 identities went from about 7.5 seconds
    to under one. A descriptor that does not resolve is remembered for the rest
    of the call as well, so the ACEs a deleted identity leaves behind cost one
    API lookup and one warning per call instead of one for every ACE.
  - `AzDoAPI_3_GroupMemberCache` matches each group's member descriptors
    through a set instead of testing every cached user and group against the
    member list with `-in`. Building the cache for 400 groups and 1,500 users
    went from 9.4 seconds to 0.75 (excluding the API calls), with the same
    members in the same order.
  - `AzureDevOpsDsc.Common` imports faster, which matters because DSC imports
    the module again for each resource invocation. The function files are
    enumerated with `System.IO` instead of `Get-ChildItem -Recurse -Include`,
    the public functions are exported in one `Export-ModuleMember` call instead
    of one call each, and the cache initializers, which two of the listed
    directories both reach, are dot-sourced once. The functions defined and
    exported are the same.
  - A resource instance keeps the authentication token its session already
    holds when that token is unexpired and was issued for the organization and
    identity in `ModuleSettings.clixml`
    (`[AzDevOpsDscResourceBase]::CanReuseAuthenticationToken()`). Until now
    every instance acquired a new one - a request to Microsoft Entra ID or the
    identity endpoint, or a new `az` process - so an export paid that for each
    exported instance. A personal access token is never kept this way, and a
    session that holds no token, such as the fresh runspace `Invoke-DscResource`
    starts, restores it exactly as before.
  - `AzDoWIPTagHygiene`: `Get-AzDoTagMisalignment` works out each canonical
    tag's normalized and digit-free forms once instead of once for every live
    tag it is compared with, and skips the edit distance for a pair whose
    lengths alone put it below `SimilarityThreshold`. Matching 982 live tags
    against 100 canonical tags went from about 16 seconds to about 2. The
    misalignments reported, their scores and their order are unchanged.
  - `AzDoIterationNodes`: `Get-AzDoIterationNodes` and
    `Format-AzDoIterationNodes` match nodes by path through an index instead of
    scanning the other list for every node. With 750 desired iterations in a
    project that has 750, `Get` went from about 7.7 seconds to under one.
  - `AzDoAreaNodes`: `Get-AzDoAreaNodes` clears the project's stale entries
    from the area node cache in one pass rather than rescanning the cache for
    every node. Reading a project with about 1,300 area nodes went from about
    4.8 seconds to about 1.5 (excluding the API call).
  - `AzDoAreaNodes`, `AzDoAreaPermission` and `AzDoIterationNodes`:
    `Get-AllAzDoClassificationNodePaths` collects the parent paths through a
    set rather than searching, and copying, an array for each one.
  - `AzDoGroupMember`: `Get-AzDoGroupMember` pairs each membership difference
    with its identity through an index by `originId`. Comparing 1,300 desired
    members with 1,400 live ones went from about 3.3 seconds to under 0.1.
  - `AzDoTestSuite`: `Get-AzDoTestSuite` hands the suite a missing suite has
    to be created under to `New-AzDoTestSuite` as `LookupResult.parentSuiteId`,
    so creating a suite no longer lists the project's test plans and the
    plan's suites a second time.
  - `AzDoTestConfiguration`: `Get-AzDoTestConfiguration` hands the `Values` it
    has already validated and parsed to `New-`/`Set-AzDoTestConfiguration` as
    `LookupResult.parsedValues`, so neither lists the project's test variables
    a second time.
  - Every resource: `DscResourceBase` remembers, per resource class, which
    properties are DSC properties and which one is the key. Both were read
    through reflection several times in each `Get()`, `Test()` and `Set()`.
  - Every resource: `Remove-CacheItem` finds the key through the cache key
    index, so removing a key that is not cached no longer scans the cache, and
    the index stays valid for the `Add-CacheItem` that usually follows instead
    of being rebuilt. `Import-CacheObject` fills the cache with a loop rather
    than a pipeline.

### Security

- Cache protection
  - Secrets are kept out of the cache in memory as well as on disk. `Add-CacheItem` now
    blanks secret variable values, service connection keys and audit stream keys
    (`Protect-AzDoCacheSecret`) before an item is stored, where previously they stayed in
    memory until the cache was next exported. `Import-CacheObject` does the same for a
    cache file written by an earlier version, and rewrites the file when it held one.
  - Cache files are encrypted at rest on Windows. `Export-CacheObject` and
    `Save-IdentityDescriptorIndex` write through the new `Write-AzDoCacheFile`, which
    encrypts the CLIXML with DPAPI for the current account, and `Import-CacheObject` and
    `Get-IdentityDescriptorIndex` read through `Read-AzDoCacheFile`. On Linux and macOS,
    where there is no DPAPI, the files stay plain CLIXML with owner-only permissions.
  - **Behaviour change (Windows):** a cache file can only be read by the account that
    wrote it, on the machine it was written on, and can no longer be opened with
    `Import-Clixml`. This is the restriction `ModuleSettings.clixml` already has. A cache
    directory copied to another machine or account must be rebuilt with
    `New-AzDoAuthenticationProvider`; reading it fails with an error that says so. Cache
    files written by earlier versions are still read and are encrypted on their next
    write. If DPAPI is unavailable the file is written unencrypted with a warning.
  - The cache is not encrypted in memory. Code in the same PowerShell process can reach
    any key or decrypt function the module holds, so it would add cost to every lookup
    without protecting anything.
- Build and release pipeline
  - Every build module in `RequiredModules.psd1` is pinned to an exact version. They
    were restored at `latest`, three with prereleases allowed, in the job that holds
    the PowerShell Gallery API key. The Build workflow now lists the versions restored.
  - `publish.yml` passes the integration test workflows `AZURE_DEVOPS_PAT` only. With
    `secrets: inherit` the Gallery API key was also available on the self-hosted runners.
  - The publish job runs in a `release` environment, so the Gallery API key can be an
    environment secret behind a required reviewer and a `v*` tag rule. `CONTRIBUTING.md`
    has the one-time setup.
  - The publish job attests the build provenance of the `.nupkg` before publishing.
  - The release tag name is passed to the validation script through the environment
    instead of being interpolated into it.
- Requests and redaction
  - `Protect-AzDoSecretString` now also redacts the exact value of every secret the
    module holds, whatever its shape: the credential it signs in with, a client secret
    or certificate password, each variable group or pipeline variable marked secret, and
    the authorization parameters of a service connection. A new private helper,
    `Register-AzDoSecretValue`, records them in memory. Values shorter than eight
    characters are not recorded. A service connection's tenant and client ids are
    therefore also shown as `<redacted>` in verbose output.
  - Project names, feed names, extension ids and work item type names are escaped where
    they are put into a request path or query string. A name containing `/`, `?`, `#`
    or `..` could address a different endpoint; a name with such a character now also
    works where it previously produced a malformed request.
  - `Invoke-AzDevOpsApiRestMethod` sends every request with a timeout (300 seconds, or
    `AZDODSC_REQUEST_TIMEOUT_SECONDS`) and stops paging when a response repeats its
    continuation token or after 10000 pages (`AZDODSC_MAX_RESPONSE_PAGES`). A request
    could previously wait, or page, for ever.

- `SECURITY.md` is now a full security policy. It adds the supported versions, what is in
  and out of scope, and the process a vulnerability report goes through (acknowledge,
  triage with a severity and a target for the fix, fix, release, coordinated disclosure).
  The list of built-in protections is expanded into a summary of how the module protects
  the credential in memory, on disk, on the network and in logs, what that does not
  cover, and what the operator has to do.
- Secret leakage and untrusted input
  - Everything written through the module's `Write-Verbose`, `Write-Warning` and
    `Write-Error` proxies, and every error message built from text the module did not
    write (an HTTP response body, an identity provider error, Azure CLI output), now
    passes through a new private helper, `Protect-AzDoSecretString`. It replaces
    `Basic`/`Bearer` header values, JSON Web Tokens, Azure DevOps personal access tokens
    and `name=value` pairs with a secret-bearing name (`client_secret`, `password`,
    `access_token`, ...) with `<redacted>`.
  - `Invoke-AzDevOpsApiRestMethod` only attaches the credential to requests for an Azure
    DevOps host (`dev.azure.com`, `*.dev.azure.com`, `*.visualstudio.com`), checked by the
    new `Test-AzDoApiHost`. Any other host is refused before the Authorization header is
    built. Azure DevOps Server hosts are named in the `AZDODSC_ALLOWED_API_HOSTS`
    environment variable (comma separated, matched exactly).
  - `Invoke-AzDevOpsApiRestMethod` escapes the continuation token it copies from a
    response header into the next request URI, and caps the response body it quotes in
    an error at 4,000 characters.
  - `Get-AzCliToken` put the whole `az` output, access token included, in the error it
    threw when that output could not be parsed as JSON, which happened whenever `az` also
    wrote a warning to stderr. The output is no longer shown, and stderr lines are
    ignored when parsing so the warning no longer breaks authentication.
  - `Export-CacheObject` blanks secret variable values, service connection keys and
    audit stream keys (`Protect-AzDoCacheSecret`) before a cache file is written, so a
    write response that echoes the request cannot put a secret on disk.
  - `New-AzDoAuthenticationProvider` validates the organization name and tenant id
    before building a URI from them, and restricts `ModuleSettings.clixml` before the
    credential is written into it instead of after.
  - Log files written by the proxies are created owner-only.
  - New test suite `tests/Unit/Modules/AzureDevOpsDsc.Common/Security/SecretLeakage.tests.ps1`:
    scans the source for secret-bearing variables in log lines and error messages, web
    requests that bypass the audited request path, secret-looking DSC properties not
    declared secret, and credential-shaped text committed to the repository; and plants
    canary credentials to check that none reaches an output stream, an exception, a log
    file or a cache file.

### Fixed

- Personal access token sign-in
  - A resource could not restore a stored personal access token: every `Get`, `Test`
    and `Set` failed with "Parameter set cannot be resolved using the specified named
    parameters". The resource base class passes `-NoVerify` when it restores the
    sign-in, and `New-AzDoAuthenticationProvider` did not accept it together with
    `-SecureStringPersonalAccessToken`. It does now; a personal access token is still
    not verified at that point, so the switch changes nothing there.
  - New integration test `Authentication.StoredSignIn`: a resource run in a new
    PowerShell process has to restore the sign-in the suite stored. The successful runs
    of the suite had all used a managed identity, so nothing exercised a stored personal
    access token.

- Examples
  - `AzDoIterationPermission` example 1 used a resource name that does not exist
    (`AzDoPermission`).
  - The remove examples for `AzDoUserEntitlement`, `AzDoProcess` and
    `AzDoNotificationSubscription` left out mandatory properties, so they did not compile.
  - The `AzDoGroupMember`, `AzDoOrganizationGroup`, `AzDoProjectGroup` and
    `AzDoProjectServices` pages imported the module under its old name, `AzDevOpsDsc`.
  - The personal access token example said `-NoVerify` is not accepted.

- Integration tests
  - The `AzDoArtifactFeedPermission`, `AzDoArtifactFeedView` and `AzDoPicklist` tests no
    longer fail when Azure DevOps returns the earlier state for a moment after a change.
    The `Test` that follows the change is repeated for up to about ten seconds
    (`Wait-TestDesiredState`).

## [1.3.0] - 2026-11-08

### Security

- Credential storage
  - `New-AzDoAuthenticationProvider` no longer leaves `ModuleSettings.clixml` and the cache
    directory with default permissions. A new private helper, `Protect-AzDoCachePath`,
    restricts everything the module writes under `AZDODSC_CACHE_DIRECTORY` to its owner:
    on Windows the ACL is replaced with an explicit, non-inherited DACL granting
    FullControl to the current user, SYSTEM and BUILTIN\Administrators only; on Linux and
    macOS files are set to mode 600 and directories to 700. `New-AzDoAuthenticationProvider`,
    `Export-CacheObject`, `Initialize-CacheObject` and `Save-IdentityDescriptorIndex` apply
    it to every directory they create and file they write, so the identity caches and
    `IdentityDescriptorIndex.clixml`, which decide which identity a permission grant
    resolves to, are covered as well. A permissions failure is a warning, never an error.
  - On Linux and macOS `Export-Clixml` stores a SecureString as hex-encoded UTF-16, so
    `ModuleSettings.clixml` holds the credential in a recoverable form.
    `New-AzDoAuthenticationProvider` now warns on those platforms that the file is
    protected only by the owner-only permissions it sets, that `AZDODSC_CACHE_DIRECTORY`
    must be a private path, and that DSC must run as the same account. `USAGE.md` and
    `CLAUDE.md` describe this.
  - `New-AzDoAuthenticationProvider` defaults to the `SecureStringPersonalAccessToken`
    parameter set. The plain-text `-PersonalAccessToken` and `-ClientSecret` parameters
    still work but warn that the secret lands in shell history, transcripts and process
    listings, and name the `-SecureStringPersonalAccessToken` / `-SecureStringClientSecret`
    alternative. Every example and the integration test framework use the SecureString
    parameters.
- Transport
  - `Invoke-AzDevOpsApiRestMethod` refuses any request that is not https before it builds
    an Authorization header. The only exceptions are the two instance metadata endpoints
    that answer http only: IMDS (`169.254.169.254`) and the Azure Arc agent on `localhost`.
    `Test-AzDevOpsApiUri` accepts https only.
- Azure Arc
  - `Get-AzManagedIdentityToken` validates both Azure Arc inputs before using them, as
    Microsoft's reference implementations do. `IDENTITY_ENDPOINT` must be an absolute
    http/https URI on `localhost`, `127.0.0.1` or `::1`; the secret file path from the 401
    challenge (`WWW-Authenticate: Basic realm=<path>`) must be a `.key` file directly inside
    the Arc tokens directory (`%ProgramData%\AzureConnectedMachineAgent\Tokens` on Windows,
    `/var/opt/azcmagent/tokens` on Linux). Anything else throws, naming the value, before a
    request is sent or a file is read. New private helpers `Test-AzDoArcSecretFilePath`
    and `Get-AzDoArcTokensDirectory`.
- Token guard
  - `AuthenticationToken.TestCaller()` no longer carries the `Write-*` and `Out-File`
    checks, which could never fire (`TestCallStack` compares whole command names, and
    arguments are evaluated before a cmdlet is on the stack). The comments above it and
    above `ServicePrincipalToken.GetClientSecret()` now say what the remaining call-stack
    check is: a guard against accidental use of the plain token outside the module's
    request path, not a security boundary. The allowed-callers behaviour is unchanged.
- Secrets in logs and exports
  - `AzDevOpsDscResourceBase` gains `FormatPropertiesForLog()`, which renders
    current-state properties for verbose logging with secret properties (those named by
    `GetDscResourceSecretPropertyNames()`) shown as `<redacted>` and hashtable-valued
    properties shown as key names only. `AzDoVariableGroup`, `AzDoServiceConnection`,
    `AzDoAuditStream` and `AzDoServiceHook` log through it, so variable values, a service
    connection's `serviceprincipalkey` and consumer credentials no longer reach DSC
    verbose logs.
  - `AzDoServiceConnection` declares `Authorization`, and `AzDoAuditStream` and
    `AzDoServiceHook` declare `ConsumerInputs`, as secret properties, so `Export()` redacts
    them through `Protect-AzDoExportedSecretProperty` instead of writing them out.
  - `AzDoVariableGroup` can create secret variables: `Variables` accepts
    `@{ NAME = @{ value = 'v'; isSecret = $true } }` alongside `@{ NAME = 'value' }`. A
    secret variable's value is never read back, compared or logged.
- CI
  - The integration test workflow no longer admits pull requests from forks. Both
    `integration-tests.yml` jobs require the pull request's head repository to be this
    repository in addition to the `resource-add/` branch prefix, and the test framework
    configuration step refuses to fall back to Managed Identity on a `pull_request` run
    (it throws if `AZURE_DEVOPS_PAT` is empty). Previously a fork's code could have run on
    the self-hosted runner under the runner VM's identity.
  - Both integration workflows wipe the module cache directory before the run and, in a
    final `if: always()` step, remove it again and restore
    `tests/Integration/TestFrameworkConfiguration.json` from git, so neither
    `ModuleSettings.clixml` nor the plain-text PAT survives the job on the runner.
  - `publish.yml` token permissions moved from workflow level to job level; only the
    `publish` job holds `contents: write` and `pull-requests: write`; the release-gate jobs
    on the self-hosted runners get `contents: read`.
  - `actions/checkout`, `actions/cache` and `actions/upload-artifact` are pinned to commit
    SHAs (v4.4.0, v4.3.0, v4.6.2) in every workflow.
  - New `script-analysis` job in `unit-tests.yml` runs PSScriptAnalyzer 1.24.0 over
    `source/Classes`, `source/Modules` and `source/Enum` with the security-focused rule
    set in the new `PSScriptAnalyzerSettings.psd1`; any finding fails the job.

### Changed

- Documentation
  - `docs/ResourceRoadmap.md` gains §12, the resources a code review found
    missing that neither the roadmap nor an open issue tracked: permission
    resources for the `Collection`, `MetaTask`, `ServiceHooks`, `AuditLog`,
    `EventSubscription` and `VersionControlItems` namespaces and for deployment
    groups and project agent queues; `AzDoWorkItemTemplate` and
    `AzDoTaskboardColumn`; `AzDoAgent`, agent pool maintenance and per-pipeline
    settings on `AzDoPipeline`; `AzDoTestResultRetentionSettings` and
    organization-wide feed permissions; and project properties and notification
    delivery settings. It also records what was checked and found already
    covered or not buildable, and a suggested order. §2, §8 and §9 point to it.
  - `docs/ResourceRoadmap.md` gains §13 for open issues #66 (Copilot code
    review) and #67 (GitHub Advanced Security), which the roadmap did not
    mention. It lists the proposed resources and the questions each issue
    must settle first, and gives an order. §8 and §9 point to it.
- Tests
  - The integration tests for `AzDoDashboard`, `AzDoOrganizationPermission` and
    `AzDoTaskGroupPermission` now read the live state back from the REST API
    after each `Set`, instead of relying only on the resource's own `Test`:
    - `AzDoDashboard`: the written description and refresh interval, no
      duplicate on a repeated `Set`, a widget added outside DSC surviving an
      update, drift made outside DSC being detected and fixed, and a team and
      a project dashboard with the same name being kept apart.
    - `AzDoOrganizationPermission`: the exact allow and deny bits, and every
      other entry on the organization root compared mask for mask against a
      snapshot taken before any write - after a `Set`, a second group's `Set`,
      a repeated `Set` and `Absent`. Also outside drift, permissions named by
      display name, and `Absent` removing only its own group's entry.
    - `AzDoTaskGroupPermission`: the same live-ACL checks on the project-level
      token, several identities in one configuration, changing a permission
      from `Deny` to `Allow`, turning inheritance off and back on, and a
      project that does not exist.
  - `New-AzDoAuthenticationProvider.tests.ps1` uses `$TestDrive` instead of a `C:\` path,
    so it passes on Linux. The known Linux-only failure count in the Common suite drops
    from 28 to 9 (the remaining `C:\`-path tests in `Export-CacheObject.tests.ps1` and
    `Initialize-CacheObject.tests.ps1`).

### Fixed

- AzureDevOpsDscNative
  - Reloading a cache no longer writes the whole cache to the output stream
    ([issue #55](https://github.com/ZanattaMichael/AzureDevOpsDsc/issues/55)).
    `Import-CacheObject` returns the collection it imported, and
    `Initialize-CacheObject`, `Refresh-CacheObject` and `Refresh-AzDoCache`
    called it for its side effect without discarding that value. Every `New-`
    and `Set-` function that ends by refreshing its cache printed the cache as
    a `Key`/`Value` table during `Invoke-DscResource`.
  - `Get-AzDoProjectServices` reports `NotFound` for a project that does not
    exist, rather than failing with `TF200016`. Its live fallback lookup now
    goes through `Resolve-AzDoProject`, which treats a 404 as no project.
  - SecureStrings are decoded correctly on Linux and macOS. `PtrToStringAuto` reads a BSTR
    as UTF-8 off Windows and returned garbage in `Add-AuthenticationHTTPHeader`
    (managed-identity cache restore), `Get-AzManagedIdentityToken` (cached token reuse),
    `Get-AzServicePrincipalCertificateToken` (the PFX password, so the PFX path did not
    work on Linux at all) and `AzDevOpsDscResourceBase.Construct()` (Workload Identity
    Federation manual-token restore). All of them, and `Get-AzServicePrincipalToken`, now
    use the new private helper `ConvertFrom-AzDoSecureString`.
  - `Get-AzDoVariableGroup` detects drift in `Description` and `Variables` (a secret is
    compared only on existence and on being secret), so `Set` runs after creation; before,
    an existing group was always reported `Unchanged`. `Set-AzDoVariableGroup` re-sends
    the live variables and description when the configuration does not state them,
    instead of clearing them. `AllowAccess` is not compared: the variable-group API does
    not expose it (use `AzDoPipelineAuthorization`).
  - `New-` and `Set-DevOpsVariableGroup` send the description on the project reference as
    well as at the top level; Azure DevOps stores only the former, so a group written
    through the resource read back with no description. After a write the resource now
    caches the group as the API reads it back rather than the write's echo, which is what
    the next `Test` compares against.

### Added

- AzureDevOpsDscNative
  - Private helpers `Protect-AzDoCachePath`, `Test-AzDoIsWindows`,
    `ConvertFrom-AzDoSecureString`, `Test-AzDoArcSecretFilePath`,
    `Get-AzDoArcTokensDirectory`, `ConvertTo-AzDoVariableGroupVariables` and
    `Test-AzDoVariableGroupVariableDrift`, each with unit tests, and secret-variable
    coverage in the `AzDoVariableGroup` integration test.
  - Added `AzDoDashboard`, class `150`, managing a team or project dashboard's
    existence, description and refresh interval (part of
    [#71](https://github.com/ZanattaMichael/AzureDevOpsDsc/issues/71)). A dashboard
    belongs to the team named in `TeamName`, or to the project when `TeamName` is
    omitted. Widgets are not managed: updates never send the widget list, so widgets
    added in the UI are kept. The API replaces a dashboard's settings on every update,
    so a setting the configuration does not state is written back with its live value
    rather than cleared. Added the private Dashboard API functions
    `Get-DevOpsDashboard`, `New-DevOpsDashboard`, `Update-DevOpsDashboard`,
    `Remove-DevOpsDashboard` and `Get-DevOpsDashboardUri`.
  - Added `AzDoOrganizationPermission` (class `151`), which manages the
    organization-level permissions in the `Collection` security namespace, such as
    *Create new projects* and *Manage enterprise policies*. Only the identities in
    `Permissions` are managed: the ACL POST replaces the whole ACL for a token, so every
    other identity's entry on the organization root is sent back unchanged, and
    `Ensure = 'Absent'` clears only the managed entries. The organization ACL is never
    deleted. The root token is read from the live ACL rather than assumed, and `Get`
    reports an error naming the tokens it saw if there is none. There is no `isInherited`
    property; the root has no parent.
  - Added `AzDoTaskGroupPermission` (class `152`), which manages permissions on a task
    group (`MetaTask` namespace, token `{projectId}/{taskGroupId}`), or on every task
    group in a project when `TaskGroupName` is omitted (`{projectId}`). It carries
    unmanaged entries, such as the creator's *Administer* grant, through the same way.
    A missing project or task group is reported as `NotFound` and nothing is written.
  - Added `Collection` and `MetaTask` branches to `New-ACLToken`,
    `ConvertTo-FormattedToken` and `Parse-ACLToken`, with round-trip tests, and a
    `Merge-AzDoUnmanagedACE` helper that adds the live entries a resource does not manage
    to a serialized ACL body.
  - For both resources, `Get` reports `NotFound` under `Ensure = 'Absent'` once none of
    the managed identities holds an entry, so `Test` passes and `Remove` stops running.

## [1.2.0] - 2026-10-04

### Changed

- Build
  - `azure-pipelines.yml` brought in line with the GitHub workflows so it runs
    on current Microsoft-hosted agents: full-history checkout for GitVersion,
    GitVersion.Tool 5.12.0 run with `DOTNET_ROLL_FORWARD=Major` (hosted images
    no longer ship .NET 6/7), unit tests run under Pester 5.7.1 as in
    `unit-tests.yml` instead of the Pester 4 `build.ps1 -tasks test` path,
    HQRM reported but non-gating, and the retired Codecov bash uploader and
    `PublishCodeCoverageResults@1` removed. The Deploy stage no longer requires a
    `dsccommunity` organization; it runs only on a `v*` tag with the pipeline
    variable `PublishRelease` set to `true`.
  - The integration workflows now cope with more than one runner carrying the
    `AZDO-AGENT` label. The v2 and v3 live-organization jobs share one
    concurrency group, so they no longer run against the organization at the same
    time and delete each other's test objects in their pre-run teardown.
  - The integration workflows no longer move module copies out of, and back
    into, the runner's standard module folders around each run - a failed move
    there stranded copies in `RUNNER_TEMP`, which the runner empties between
    jobs. They load the module only from their workspace build and now fail,
    naming each one, if a copy is installed in a standard module folder.
    `tests/Integration/README.md` lists what an `AZDO-AGENT` machine needs.
  - `scripts/redeploy-module.ps1` no longer copies the build into
    `Documents\PowerShell\Modules`. It puts `output\builtModule` at the front of
    `PSModulePath` for the current session and warns about any copy in a
    standard module folder.
- AzureDevOpsDscNative
  - `AzDoProject.ProcessTemplate` no longer restricts a project to the four
    system processes (`Agile`, `Scrum`, `CMMI`, `Basic`) via `ValidateSet` -
    any process name known to the organization, including an inherited
    process, is accepted and resolved against the `LiveProcesses` cache,
    falling back to a live lookup. `Set` can now change a project's process: `Get-AzDoProject`
    compares the project's current process against the desired one and, when
    they differ, resolves both to their system-process ancestor
    (`Get-AzDoProcessFamilyRootId`) to decide whether Azure DevOps will permit
    the migration. A compatible change (moving between a system process and
    one of its inherited children, or between two inherited children of the
    same parent) is applied via the new `projectprocessmigration` endpoint
    (`Move-DevOpsProjectProcess`); an incompatible one - crossing unrelated
    process families - is refused with a clear error in both `Get` and `Set`,
    since `Get`'s `Error` status still routes to `Set` and the refusal has to
    be repeated there to hold. Previously, `ProcessTemplate` was listed in
    `GetDscResourcePropertyNamesWithNoSetSupport()` and `Update-DevOpsProject`
    took a `ProcessTemplateId` parameter it never referenced, so a process
    change on an existing project was always a silent no-op ([issue #75](https://github.com/ZanattaMichael/AzureDevOpsDsc/issues/75)).
  - `AzDoBranchPolicy` now detects drift in `PolicySettings`, not just `isEnabled`/
    `isBlocking` - raising a stated approver count or changing a stated build
    definition id is now caught by `Test()` like any other property. Only the keys
    the configuration states are compared, normalized through the new
    `ConvertTo-NormalizedPolicySettingValue` (used for comparison only; what gets
    written back is always the configuration's own value), so an int the API reads
    back as a double, or a nested settings object read back as a `PSCustomObject`,
    is not read as drift ([issue #74](https://github.com/ZanattaMichael/AzureDevOpsDsc/issues/74)).
  - Fixed `Get-AzDoBranchPolicy` reporting `Unchanged` for a policy mutated outside
    of DSC (directly via the REST API or the portal) as long as that policy stayed
    in the `LiveBranchPolicies` cache. A cache hit was used for comparison as-is,
    with no re-check against the API; a live refresh is now stale only until some
    unrelated `Set()`/`New()`/`Remove()` happened to touch that cache entry. `Get-`
    now re-fetches a cached policy by id through the new `Get-DevOpsBranchPolicy`
    and prefers that live copy for comparison, falling back to the cached value if
    the refresh call fails so a transient API error does not turn into a false
    "not found".
  - `AzDoBranchPolicy` now supports several policies of the same `PolicyType` on
    one branch (two build validation policies pointing at different pipelines,
    several status checks) via the new optional `PolicyIdentifier` property, which
    names a value expected among that policy's settings (a build definition id, a
    status check name, a reviewer's display name) to tell the policies apart. Left
    unset, behaviour is unchanged: the first policy of that type found in scope is
    used, as before. The resource still has exactly one `[DscProperty(Key)]`
    (`ProjectName`); `PolicyIdentifier` is a second, optional discriminator, not a
    key.
  - `AzDoBranchPolicy` no longer hardcodes its scope to one repository and one
    exact ref. `RepositoryName` can be left empty for a cross-repository scope,
    `BranchName` can be left empty for a repository-wide scope (used by policy
    types with no ref, such as the repository settings policies), and the new
    `MatchKind` property (`Exact`, the default, or `Prefix`) scopes to every branch
    whose name starts with `BranchName` rather than to one branch. The live lookup
    now fetches every policy of the matching type in scope and matches client-side
    through the new `Test-AzDoBranchPolicyScopeMatch`, since the API's per-ref
    filter cannot express a prefix, repository-wide or cross-repository scope. A
    `Set()` that only changes `PolicySettings` now carries the policy's existing
    `scope` over instead of dropping it, since the API replaces the whole
    `settings` object (which `scope` lives inside) on every PUT.
  - `AzDoCheckConfiguration.ResourceType` now also accepts `queue`, `variablegroup` and
    `securefile`, so a check (Approval, Branch control, Business Hours, ...) can be attached to
    an agent queue, a variable group or a secure file, not only an environment, repository or
    service connection (#77). `queue` resolves to the **project** queue id
    (`distributedtask/queues`, the `LiveAgentQueues` cache) by name within `ProjectName`, not the
    org-level agent pool id. The name-to-id resolution that `New-AzDoCheckConfiguration` used to
    do inline is factored into the new private helper `Resolve-AzDoCheckTargetResource`, shared
    across all six resource types and covered by its own unit tests. A `BranchControl` check
    type entry was also added to the `CheckType` map; unlike `Approval`, Branch Control (and
    Business Hours) share one "Task Check" type id and are distinguished by a
    `Settings.definitionRef` the caller supplies - see the updated
    `source/Examples/Resources/AzDoCheckConfiguration.md` for the exact shape.
- Performance
  - `Set()` now runs the resource's `Get` function once instead of twice:
    `SetToDesiredState()` reads the current state and passes it to a new
    `GetDscRequiredAction([Hashtable])` overload rather than reading it again.
  - The fixed 2-second sleep after every `Set()` is gone. `GetPostSetWaitTimeMs()`
    now defaults to `0`; a resource whose API needs time before a write is
    readable overrides it.
  - Caches are loaded on first use. `Construct()` no longer initializes every
    cache type (with `-Debug` forced on) each time a resource is instantiated;
    `Get-CacheObject` already imports a cache when it is first read. A missing
    cache file is now reported as verbose output rather than a warning, since
    it is the normal state for a cache nothing has written yet.
  - Cache lookups no longer copy or scan the whole cache:
    - `Get-CacheObject` returns the live cache list instead of letting
      PowerShell unroll it into a copy on every read. An empty cache comes back
      as an empty list rather than `$null`, and a cache stored as an array is
      normalized to a `List[CacheItem]` once.
    - `Add-CacheItem` and `Get-CacheItem` find a key through a new
      case-insensitive key index (`Get-CacheKeyIndex`) instead of a
      `Where-Object` scan, so filling a cache is linear rather than quadratic.
      The index is rebuilt whenever the cache list is replaced or its count
      changes, and a cache holding a duplicate key falls back to scanning.
    - `Add-CacheItem` replaces an existing key in place instead of copying the
      cache through `Remove-CacheItem`.
    - `Find-Identity` filters the group, user and service-principal caches with
      `.Where()` instead of copying each one per ACE.
    - `CacheItem` stamps its creation time with `[datetime]::Now` rather than
      a `Get-Date` call.
- Documentation
  - `docs/ResourceRoadmap.md` records that organization-scoped pipeline settings (#83)
    are blocked. There is no organization-scoped `_apis/build/generalsettings` route: the
    live organization answers `404 The controller for path '/_apis/build/generalsettings'
    was not found`. No resource was built, and the next step is a spike of the route the
    portal uses.

### Fixed

- Integration tests
  - `AzDoQueryPermission` and `AzDoWorkItemQuery` create their query folder
    through the new `Invoke-TestQueryFolderSet`. It retries the
    `TF401256: You do not have Write permissions for query Shared Queries` 403
    that a project returns for a few seconds after it reaches `wellFormed`.
    `Invoke-AzDevOpsApiRestMethod` no longer retries a 403, and that retry
    used to hide the delay.
  - `AzDoReleaseDefinitionPermission` calls `Enable-TestClassicPipeline` before
    creating its classic release definition, and skips when an organization
    policy forbids classic pipelines, as `AzDoTaskGroup` and
    `AzDoDeploymentGroup` already do.
  - `AzDoPicklist` polls for up to 30 seconds for the removed picklist to
    drop out of the picklist list. The list could still return it for a moment
    after a successful DELETE.
  - `Get-MIToken` requests its token with `-NoAuthentication`, which
    `Invoke-APIRestMethod` now honours. It used to build an Authorization
    header from `$Global:DSCAZDO_AuthenticationToken`, so after a test whose
    token request failed had left that global null, the post-run teardown
    threw before cleaning up or reporting the test results.
- AzureDevOpsDscNative
  - `Invoke-AzDevOpsApiRestMethod -AzureArcAuthentication` retries a 408, 429
    or 5xx from the Azure Arc token endpoint like any other request. It used to
    hand every error straight back to `Get-AzManagedIdentityToken`, which
    only needs the 401 challenge unchanged, so a throttled token request failed
    the resource being constructed. It showed up as a 429 failing
    `[AzDoProject]::Export()` and `[AzDoGitRepository]::Export()`.
  - `Invoke-AzDevOpsApiRestMethod` no longer throws "Unable to find type
    [APIRateLimit]" on a 429 or a response carrying rate-limit headers. The
    class lives in the root module, which the nested `AzureDevOpsDsc.Common`
    module cannot resolve type names from; it now builds the object through
    the new `New-APIRateLimit` function, as the token classes already do.
  - The nested `AzureDevOpsDsc.Common` module now imports the
    `DscResource.Common` copy shipped beside it. It called `Get-LocalizedData`
    without importing it, so the command was found through auto-discovery as an
    export of `AzureDevOpsDscNative`, which was itself still loading. Every
    process that had not already imported `DscResource.Common` globally failed
    to load the module with "the module could not be loaded". That included
    each `dsc resource get/test/set` call through the DSC v3 PowerShell adapter.
  - The identity cache initializer (`AzDoAPI_7_IdentitySubjectDescriptors`)
    re-added every group, user and service principal with the whole cache item
    as its value, so `.value.ACLIdentity` read `$null` for all of them and every
    descriptor lookup in `Find-Identity` missed the cache and fell through to
    the API. The resolved identity is now stamped onto the cached item in place.
  - `Invoke-AzDevOpsApiRestMethod` retry and rate-limit handling:
    - A 429 without a `Retry-After` header stored the retry interval
      (milliseconds) in a field read as seconds, so the next attempt slept for
      250 seconds. It now backs off exponentially in milliseconds.
    - `Retry-After` was read with a string indexer that PowerShell 7's
      `HttpResponseHeaders` does not have, so it was never found. It is now read
      from any header shape, as seconds or an HTTP date.
    - Non-transient errors (400, 401, 403, 404, 409 and other 4xx except 408 and
      429) are no longer retried; they throw on the first failure. Network
      errors, 408, 429 and 5xx are still retried, and there is no sleep after the
      final failed attempt.
    - `X-RateLimit-Remaining`, `X-RateLimit-Reset` and `Retry-After` are now read
      from successful responses, so the "close to throttled" slow-down acts on
      what Azure DevOps reports; a `Retry-After` wait is honoured once instead of
      before every request until the next success.
    - `APIRateLimit.xRateLimitRemaining` defaults to `-1` (not reported) rather
      than `0`, which read as an exhausted budget and added an extra wait after
      every 429.
    - With `-NoAuthentication`, the caller's own `Authorization` header was
      cleared after the first attempt, so every retry was sent unauthenticated.
      The header is now cleared only when the function added it. The
      authentication header check also tested a non-existent `Authentication`
      key; the module token header is now set explicitly before every request.
  - Fixed `Get-AzDoProject` throwing "Process template '' not found" instead
    of naming the process that was actually missing - the "not found" error
    interpolated an unrelated, always-null variable rather than the
    `-ProcessTemplate` parameter it was given ([issue #75](https://github.com/ZanattaMichael/AzureDevOpsDsc/issues/75)).
  - Fixed `AzDoProject` failing with "Process template '<name>' not found"
    when the process was created by an `AzDoProcess` resource earlier in the
    same configuration. `Get`, `New` and `Set` looked the name up only in the
    `LiveProcesses` cache, and each resource invocation runs in its own
    runspace, so a process created by another resource was not in it. They
    now use `Resolve-DevOpsProcess`, which falls back to a live lookup and
    caches what it finds ([issue #75](https://github.com/ZanattaMichael/AzureDevOpsDsc/issues/75)).
  - Fixed `AzDoServiceConnection` refusing to create a connection whose `Data`
    carries `url`. `New-DevOpsServiceConnection` lifted `Data.url` to the
    endpoint's top-level `url` but also left it inside `data`, which accepts only
    the inputs the connection type declares, so the API answered
    `400 Following fields in the service connection are not expected: url`.
    `url` is now sent once, at the top level.
  - Fixed `Set-DevOpsServiceConnection` failing every service connection update.
    The update body carried no top-level `url` (`400 "Value cannot be null.
    Parameter name: endpoint.Url"`) and sent a flat `Authorization` hashtable as-is,
    where `New-DevOpsServiceConnection` already did both. It now sends `Data.url` as
    the top-level `url`, falling back to the existing connection's `url`, and nests
    credential values under `authorization.parameters` the same way `New-` does. The
    `url` is sent top-level only, not also inside `data`: the update's audit record
    rejects the repeated key with `AuditLogEntryContainsDuplicateDataKeyException`
    (`key=url`). `Set-AzDoServiceConnection` also throws, after caching the update,
    when sharing with or unsharing from a project fails, instead of writing an error
    the DSC caller never sees; and when `SharedWithProjects` is not configured it
    keeps the projects the connection is already shared with in the update (#79).
  - Fixed `Set-AzDoServiceConnection` failing every update with a missing
    mandatory `ConnectionType` parameter. `ConnectionType` is one of the class's
    no-Set-support properties, so the base class removes it before calling `Set-`,
    and the function declared it as mandatory. It is now optional, and when it is
    absent the existing connection's type is sent. This affected every
    `AzDoServiceConnection` update, not only sharing (#79).
  - Fixed the Windows PowerShell integration workflow (`integration-tests.yml`)
    testing the resource classes of a stale, hand-deployed copy of the module
    rather than the ones the job had just built. Every `shell: pwsh` step is a new
    `pwsh` started by the runner, and such a `pwsh` re-adds the default module
    directories to the `PSModulePath` it inherits - the runner's profile directory,
    where `scripts/redeploy-module.ps1` deploys `AzureDevOpsDscNative`, among them.
    The workflow's `PSModulePath` rewrite, and the single-copy assertion made with
    it, therefore held only in their own step, and `Invoke-DscResource` in the test
    step loaded the classes from the profile copy. Changes to resource functions
    were exercised correctly, but a pull request adding a class property failed
    with `The property '<Name>' cannot be found on this object`, and one relaxing a
    `ValidateSet` still had the old set enforced. The workflow now shelves those
    copies for the duration of the job and restores them in an `always()` step, in
    the same way (and with the same record format) as `integration-tests-v3.yml`,
    and repeats the single-copy assertion in the test step itself.
  - Fixed `AzDoPipeline` never being able to update a pipeline
    ([#81](https://github.com/ZanattaMichael/AzureDevOpsDsc/issues/81)). `Set-DevOpsPipeline`
    sent a `PATCH` to `_apis/pipelines/{id}`, which the Pipelines API refuses with
    `405 Method Not Allowed` - it has no update verb. This was masked because `Get` compared
    nothing and always reported `Unchanged`, so `Set` was never reached. A YAML pipeline is a
    build definition underneath, so `Set-DevOpsPipeline` now reads that definition, changes
    the name, folder, YAML path, default branch and (only when its type, name or service
    connection differs) the repository, and writes the whole definition back with a `PUT`;
    everything else on the definition is sent back as it was read. It throws on a failed
    read or write rather than returning nothing.
  - Fixed a newly created `AzDoPipeline` reporting drift on the first `Test()`. The Pipelines
    API create call takes no default branch, so `New-AzDoPipeline` now applies the configured
    name, folder, YAML path and default branch through `Set-DevOpsPipeline` straight after the
    create, having cached the new pipeline first so a failure there is retried as an update
    rather than a second create. `Set-AzDoPipeline` likewise caches the updated pipeline in
    the shape the Pipelines API lists (which the pipeline permission resources read) before
    writing any `Variables`.
  - Fixed `AzDoGitRepository`'s `SourceRepository` property being documented but silently
    ignored: `New-GitRepository` only ever sent `name`/`project.id` to the API, so setting it
    quietly created an empty repository instead of seeding one from anywhere
    ([issue #73](https://github.com/ZanattaMichael/AzureDevOpsDsc/issues/73)).
    `SourceRepository` now drives two paths, picked by the new `SourceType` property
    (`'Import'`/`'Fork'`, inferred from the value's shape - a URL or SSH remote versus a bare
    or `Project/Repo` name - when not set explicitly):
    - `Import` clones an external Git URL into the newly-created repository via the Import
      Requests API (new private function `New-GitImportRequest`), then polls it (new private
      function `Wait-DevOpsGitImportRequest`, following the `Wait-DevOpsProject` do/while +
      explicit `$completed` flag pattern) until it reports `completed`, `failed` or `abandoned`.
      A failed import, an abandoned one, or one that does not finish within the timeout is
      surfaced as an error rather than left as a silently-empty repository.
    - `Fork` creates the repository with `parentRepository` set to an existing repository
      resolved from `SourceRepository` - either a bare name in the same project, or
      `Project/Repo` to fork from a different one.
    - A new `ImportServiceConnectionName` property supplies the generic Git service connection
      used to authenticate an `Import` against a private source; omitted, the source is
      assumed public.
    All three properties are creation-time only - they are listed in
    `GetDscResourcePropertyNamesWithNoSetSupport()` (alongside the pre-existing identity
    properties `ProjectName`/`RepositoryName`, which must never be added there) so an existing
    repository is never re-imported or re-forked by `Set()`, and `Test()` never reports drift
    on them.
  - Added an `IsDisabled` property to `AzDoGitRepository`. Unlike the source properties above,
    it is a plain repository attribute the API can change at any time, so it is compared by
    `Get-AzDoGitRepository` and applied by the new private function `Set-GitRepository`
    (`PATCH .../_apis/git/repositories/{id}`) on every `Test()`/`Set()`, not just at creation.
- AzDoBranchPolicy
  - Fixed `New-` and `Get-AzDoBranchPolicy` mangling any branch name that starts
    with one of the characters `r`, `e`, `f`, `s`, `/`, `h`, `a` or `d`. Both built
    the policy's `refName` with `$BranchName.TrimStart('refs/heads/')`; .NET has no
    `TrimStart(string)` overload, so PowerShell bound the argument to
    `TrimStart(char[])`, which strips any leading character in that set rather than
    the literal prefix. `develop` became `refs/heads/velop`, `feature/login` became
    `refs/heads/ture/login`, and so on - the policy was silently created on a ref
    that did not exist, and because `Get()` built the same wrong ref to look it up,
    `Test()` reported the configuration as compliant while the real branch had no
    policy at all. Both functions now go through a new shared helper,
    `Format-AzDoBranchRefName`, which removes a literal `refs/heads/` prefix instead
    (`-replace '^refs/heads/', ''`) and leaves an already-qualified name unchanged.
    Fixes #72.

    Deployments that already applied a branch policy through the buggy code may
    hold a stale policy scoped to a mangled ref (e.g. `refs/heads/velop`). The fix
    changes the ref `Get()` looks up, so the next `Test()`/`Set()` creates the
    correct policy alongside the stale one rather than replacing it - review each
    affected project's branch policies and remove the mangled-ref entries by hand.

### Added

- AzureDevOpsDscNative
  - `AzDoPipeline` now supports GitHub, GitHub Enterprise and Bitbucket repositories, and
    pipeline variables ([#81](https://github.com/ZanattaMichael/AzureDevOpsDsc/issues/81)):
    - Added the `RepositoryType` property (`TfsGit` default, `GitHub`, `GitHubEnterprise`,
      `Bitbucket`) and the `ServiceConnectionName` property, required for the three
      non-`TfsGit` types and resolved to a connection id via the new helper
      `Resolve-AzDoServiceConnection`. Added `Convert-AzDoPipelineRepositoryType`, which
      translates the resource's repository type names (the Build Definitions API's) into the
      Pipelines API's for the create call, and `Get-AzDoPipelineRepositoryUrl`, which gives the
      clone URL the build definition records when the repository changes.
    - Added the `Variables` property (an array of `@{ Name; Value; IsSecret; AllowOverride }`
      hashtables) and the private API function `Set-DevOpsPipelineVariables`, which reads the
      build definition, replaces only the named variables in its `variables` map, and writes
      the whole definition back. Only the variables listed in the configuration are managed;
      other variables already on the pipeline are left untouched.
    - Secret variable values are write-only: Azure DevOps never returns one, so drift
      detection for a secret variable compares only its presence and its
      `IsSecret`/`AllowOverride` flags, never its value; `New`/`Set` always write the value
      the configuration currently holds.
    - The live CI organization has no GitHub or Bitbucket service connection, so the
      `GitHub`/`GitHubEnterprise`/`Bitbucket` repository types and the
      `ServiceConnectionName` resolution path are covered by unit tests only. The integration
      suite exercises `Variables` (create, update, secret rotation, no-drift `Test`) against a
      `TfsGit` pipeline in `tests/Integration/Resources/AzDoPipeline.Variables.tests.ps1`. See
      `docs/ResourceRoadmap.md` §8b.
  - Added `docs/Spikes/TenantScopedPolicies.md`, the spike for #85 covering the five
    tenant-scoped policy candidates (`AzDoPatPolicy`, `AzDoOrganizationCreationPolicy`,
    `AzDoBillingSettings`, `AzDoExtensionPolicy`, `AzDoAuditLogAlert`). All five fail the
    spike's build rule and no resources were built: the PAT and org-creation tenant
    policies have no documented REST route and need a Microsoft Entra tenant-admin
    identity outside this module's auth model; billing settings are excluded outright
    because every write is a purchase or billing change; the extension policy toggles
    have no documented route; and audit log alerting is not a distinct feature, it folds
    into the shipped `AzDoAuditStream` (#69). `docs/ResourceRoadmap.md` §7/§9 updated
    with the verdicts and a link to the spike; reserved class prefixes `130`-`131` are
    left unused.
  - Added the private helper `Get-AzDoApiUri`, which centralizes resolution of the base
    URL for each Azure DevOps REST API service (`Core`, `Identity`, `Entitlements`,
    `Feeds`, `Audit`, `Release`) instead of leaving it inlined per call site. It also
    accepts an on-premise `-ServerUrl` (Azure DevOps Server collection URL), returning it
    for every service that has a Server-side equivalent and refusing `Entitlements` and
    `Audit`, which do not. This is the foundation increment of the Azure DevOps Server
    support plan tracked in
    [#91](https://github.com/ZanattaMichael/AzureDevOpsDsc/issues/91) (see
    `docs/AzureDevOpsServerSupport.md`); it is not wired into any existing call site and
    does not change authentication, so no existing behavior changes.
  - Added DSC v3 `Export()` support (#92), starting with `AzDoProject` and
    `AzDoGitRepository`. Each supporting class gets its own parameterless static
    `Export()` (matching how DSC v3's PowerShell adapter reflects for and invokes an
    export method), delegating to a shared `AzDevOpsDscResourceBase::ExportDscResourceInstances()`
    helper that dispatches to a resource's `Export-<ResourceName>` function by the same
    naming convention as `Get`/`New`/`Set`/`Remove`, and converts each returned hashtable
    into a typed instance. This lets an existing organization be onboarded from its live
    state instead of a hand-written configuration - see USAGE.md, "Onboarding an Existing
    Organization with Export". A resource with no exporter fails clearly ("export is not
    implemented for `<ResourceName>`") rather than returning nothing. Any property a
    resource declares secret is replaced in exported output with a fixed placeholder and a
    warning naming the resource and property, via the new shared
    `Protect-AzDoExportedSecretProperty` helper. `Export-AzDoProject` and
    `Export-AzDoGitRepository` emit only the properties their resources can `Set`, in the
    exact form `Get` reports them, so `Export()` followed by `Test()` reports
    `InDesiredState = $true` with no further editing. Other resources are not yet
    exportable; see `docs/ResourceRoadmap.md`.
  - Added `AzDoEnvironmentKubernetesResource`, `AzDoEnvironmentVMResource` and
    `AzDoDeploymentGroupTarget` (classes `125`-`127`), closing the deployment-target
    gap tracked as `AzDoDeploymentGroupAgent` in the resource roadmap (#82).
    `AzDoEnvironmentKubernetesResource` creates and manages a Kubernetes namespace
    resource on a pipeline environment via a service connection; because its
    provider API has no Update call, any drift - including Tags - is corrected by
    deleting and recreating the resource, which changes its id, rather than by
    silently ignoring it. The property the issue named `ResourceName` is exposed as
    `KubernetesResourceName` instead, since `ResourceName` is reserved elsewhere in
    this module. `AzDoEnvironmentVMResource` and `AzDoDeploymentGroupTarget` manage
    tags and removal of an already-registered VM resource or deployment group
    target; both are agent-install-only by design (there is no REST call that
    registers one), so `Present` against a machine with no agent registered makes
    `Get` return an `Error` status and `Set` **throw** a clear install-the-agent
    message rather than silently doing nothing, while `Absent` against the same
    unregistered machine is treated as the desired state.
  - Added the private API helpers `New-/List-/Remove-DevOpsEnvironmentKubernetesResource(s)`,
    `List-/Set-/Remove-DevOpsEnvironmentVMResource(s)` and
    `List-/Set-/Remove-DevOpsDeploymentGroupTarget(s)`, plus the
    `LiveEnvironmentKubernetesResources`, `LiveEnvironmentVMResources` and
    `LiveDeploymentGroupTargets` cache types. The Kubernetes provider has no list
    operation, so `List-DevOpsEnvironmentKubernetesResources` reads the
    environment's resource references and then each Kubernetes resource by id.
  - `AzDoServiceConnection` can now share the service connection it manages with
    other projects (#79), via two new properties: `SharedWithProjects` (the project
    names to share with, in addition to the owning `ProjectName`) and
    `SharedNameOverrides` (a per-project display name, for when the shared copy
    should not carry the same name as the original). `New-AzDoServiceConnection`
    sends the full `serviceEndpointProjectReferences` array, resolved through the new
    helper `Resolve-AzDoSharedProjectReferences`, with the create (POST) call.
    `Set-AzDoServiceConnection` sends the update (PUT) only the references the
    connection already has, because the update call edits existing references but
    does not share with a new project, and shares with each added project through
    the new `Add-DevOpsServiceConnectionProjectReferences`, which calls the
    documented share endpoint (`PATCH .../serviceendpoint/endpoints/{id}`) with the
    added references and their `SharedNameOverrides` names. Dropping a project from
    `SharedWithProjects` unshares it individually (`DELETE .../{id}?projectIds=...`)
    rather than deleting and recreating the connection, which would have changed its
    id and broken any ACL token or pipeline reference to it. Comparison only happens
    when `SharedWithProjects` is bound (checked by value, not
    `$PSBoundParameters.ContainsKey(...)`, since `Invoke-DscResource` always binds
    every DSC property and the class properties have no default initializer, so
    `$null` is what "not configured" looks like), so a configuration that never
    mentions sharing leaves whatever sharing exists (however it got there) alone.
    Removing the connection from its owning project still removes it everywhere it
    is shared - Azure DevOps has no "orphan and promote" operation for this - so
    `Remove-AzDoServiceConnection` now warns, naming the other projects, before doing
    so rather than deleting silently, and declares
    `SharedWithProjects`/`SharedNameOverrides` so the base class's blanket property
    splat onto `Remove-` does not fail with an unknown-parameter error. ACL tokens
    are anchored to the owning project and the connection's own id, so permissions
    are unaffected by sharing.
  - Variable group sharing, also asked for in #79, is not included. Azure DevOps
    Services answers `"Sharing of variable group is not allowed."` to the create
    (POST), the update (PUT) and the documented share call (`PATCH
    .../distributedtask/variablegroups?variableGroupId={id}`) alike, so there is no
    route a resource could use. `AzDoVariableGroup` is unchanged, and
    `docs/ResourceRoadmap.md` records the gap as blocked by the service.
  - Added the private helper `Resolve-AzDoSharedProjectReferences`, used by
    `AzDoServiceConnection`, which turns `ProjectName` + `SharedWithProjects` +
    `SharedNameOverrides` into the project-reference array the API expects,
    resolving each project through `Resolve-AzDoProject` and de-duplicating and
    dropping blanks so a repeated or empty entry in `SharedWithProjects` cannot
    produce a malformed reference.
  - Extended `AzDoOrganizationSettings` with five more *Organization settings -> Policies*
    properties: `EnableIPConditionalAccessPolicyValidation`, `LogAuditEvents`,
    `AllowTeamAdminsToInviteUsers`, `EnableRequestAccess` (with `RequestAccessUrl`) and
    `EnableArtifactsFeedUpstreamProtection` (#84). Unlike the resource's original five
    properties, which read/write `_apis/settings/entries/host`, these are backed by the
    organization policy API, added as the new `Get-/Set-DevOpsOrganizationPolicy` private
    helpers and a single `Get-DevOpsOrganizationPolicyMap` mapping properties to policy names.
    Policies are written with a JSON-patch array to `_apis/OrganizationPolicy/Policies/{policyName}`,
    and read in one call from the policy page's data provider (`_apis/Contribution/HierarchyQuery`,
    falling back to the page's `__rt=fps` data route). For identities the page routes answer with
    no data, each policy is read from that same policy route with a GET, which needs a
    `defaultValue` query parameter (405 without it), on the organization host and then on
    `vssps.dev.azure.com`; the defaults are declared per policy in the map. A failed policy read is an error
    only when a policy property is configured, so a configuration of the original five properties
    does not depend on it. The policy properties are tri-state strings (`'true'`, `'false'`,
    or `''` for unmanaged) rather than booleans: the resource base class passes every
    property, so an unset boolean would have switched the policy off. `LimitUserVisibility`
    was left out: it is a preview-feature flag rather than a confirmed organization policy, and
    is documented as excluded in `docs/ResourceRoadmap.md`. Setting `LogAuditEvents` to `'false'`
    now warns that any `AzDoAuditStream` on the organization will receive nothing while auditing
    is off. This closes out the `AzDoOrganizationPolicy` item in `docs/ResourceRoadmap.md` §7.
  - Added `AzDoTestVariable`, `AzDoTestConfiguration`, `AzDoTestPlan` and
    `AzDoTestSuite`, covering test plan management (#87): shared test variables and
    their allowed values, named configurations that combine variable values,
    top-level test plans (area path, iteration, owner, schedule, state and an
    optional automated-run build pipeline), and the static, query-based and
    requirement-based test suites beneath a plan's root suite. A suite's identity
    is its path under the plan's root suite, the same way `AzDoQueryFolder` treats
    query folder paths; a `DynamicTestSuite`'s WIQL is compared with
    `ConvertTo-NormalizedWiql` and always written back exactly as supplied, and
    removal of a suite that still has children is refused unless
    `AllowRecursiveDelete` is set. There is no test-plan security namespace -
    'Manage test plans' and 'Manage test suites' are CSS (area path) permissions
    already covered by `AzDoAreaPermission`, so no `AzDoTestPlanPermission`
    resource was added. Creating or updating plans and suites requires the DSC
    identity to have a Test Plans license/access level in the organization.
  - Added the private Test Plan API functions `Get-/New-/Update-/Remove-DevOpsTestVariable`,
    `Get-/New-/Update-/Remove-DevOpsTestConfiguration`,
    `Get-/New-/Update-/Remove-DevOpsTestPlan` and
    `Get-/New-/Update-/Remove-DevOpsTestSuite`, plus the helpers
    `ConvertTo-AzDoTestConfigurationValue` (validates a configuration's
    `'Variable=Value'` pairs against existing test variables), `Format-AzDoTestSuitePath`
    and `Resolve-AzDoTestSuitePath` (walk a plan's flat suite list to find a suite
    by path, since the Test Plan API has no get-suite-by-path endpoint).
  - Added `ReleaseManagement` support to `New-ACLToken`, `ConvertTo-FormattedToken`
    and `Parse-ACLToken`, with the token patterns in the localized data files
    (#86). The namespace addresses a project's release root by project id alone,
    a folder by path, and a definition by numeric id - with the folder segment
    omitted from a definition's token when the definition lives at the root
    rather than written out as a literal empty segment.
  - Added `AzDoReleaseFolder`, a resource managing folders in a project's classic
    Release folder tree, on the `vsrm.dev.azure.com` host (#86). Reuses
    `Format-AzDoPipelineFolderPath` for path normalization, since Release folder
    paths follow the identical backslash-rooted convention as pipeline folders.
    The release root cannot be managed as a folder in its own right. Deleting a
    folder that still has sub-folders or release definitions is refused unless
    `AllowRecursiveDelete` is set. Creation fails with a clear error naming the
    org setting when classic Release Management creation has been disabled,
    rather than surfacing a raw 403/400.
  - Added the private Release Folder API functions `List-DevOpsReleaseFolders`,
    `New-DevOpsReleaseFolder`, `Update-DevOpsReleaseFolder`,
    `Remove-DevOpsReleaseFolder` and `Get-DevOpsReleaseDefinitionsInFolder`.
  - Added `AzDoReleaseFolderPermission`, a resource managing the ACL on a classic
    Release folder via the `ReleaseManagement` security namespace (#86).
    Permissions are set on folders and inherited by the definitions beneath them;
    omitting `FolderPath` targets the project's release root. Removing the ACL on
    the release root is refused, since that token has no parent to inherit from.
  - Added `AzDoReleaseDefinitionPermission`, a resource managing the ACL on a
    single classic Release definition via the `ReleaseManagement` security
    namespace (#86). The definition is resolved by name - optionally
    disambiguated by the folder it lives in - through the live
    `release/definitions` search endpoint, since `AzDoReleaseDefinition` itself
    (issue #86's remaining scope) does not yet populate a `LiveReleaseDefinitions`
    cache entry for it to reuse.
  - Added the private API function `Find-DevOpsReleaseDefinition`, resolving a
    Release definition name (and optional folder) to its numeric id and path via
    the `release/definitions` exact-name-match search.
  - Added `AzDoBuildRetentionSettings` (class `143`), a resource managing a project's run
    and artifact retention policy (`_apis/build/retention`): `DaysToKeepRuns`,
    `DaysToKeepArtifacts` (artifacts, symbols and attachments), `DaysToKeepPullRequestRuns`
    and `RunsToRetainPerProtectedBranch`. Retention is a compliance setting - too short a
    window loses audit evidence, too long costs storage - and was previously unmanaged.
    Only the settings a configuration actually specifies are compared and applied; each is
    validated against the org's own live `min`/`max` bounds (read from the API, never
    hard-coded) and an out-of-range value is refused before any PATCH is sent, including
    when a prior `Get` already flagged it and still routed to `Set`. Modeled on
    `AzDoPipelineSettings`: `Ensure = 'Absent'` is a documented no-op and `New` delegates to
    `Set`. Out of scope: the classic-pipeline-era `maximumRetentionPolicy` /
    `defaultRetentionPolicy` values at `_apis/build/settings`, which apply only to the
    classic build/release experience being retired alongside classic release management
    (#86). Resolves #88.
  - Added the private BuildRetentionSettings API functions
    `Get-DevOpsBuildRetentionSettings` and `Set-DevOpsBuildRetentionSettings`. The
    retention API reads and writes the settings under different names (`purgeRuns` is
    written as `runRetention`, `purgeArtifacts` as `artifactsRetention`,
    `purgePullRequestRuns` as `pullRequestRunRetention`) and silently ignores a name it
    does not know, so `Set-DevOpsBuildRetentionSettings` takes the read-side names,
    translates them, and throws on any other name rather than send a no-op PATCH.
  - Added `AzDoWikiPage`, a resource managing the content and sibling order of a
    single page in a project wiki (#89). Content can be supplied inline or read
    from a local file via `ContentPath`; comparisons ignore line-ending and
    trailing-whitespace differences so re-formatted content is not reported as
    drift, but the configuration's own text is always what gets written back.
    Updates use the page's ETag as `If-Match`, so a page changed out of band since
    the last `Get` is caught as a conflict rather than silently overwritten.
    Reordering a page among its siblings uses the wiki `pagemoves` endpoint and is
    only attempted when `Order` is configured. Deleting a page also deletes its
    sub-pages, so removal is refused unless `AllowRecursiveDelete` is set. Code
    wikis are not supported and are refused with a clear error. The wiki API does
    not create parent pages, so each parent is declared as its own `AzDoWikiPage`;
    creating a page whose parent is missing fails naming the parent to declare.
  - Added the private WikiPage API functions `Get-DevOpsWikiPage`,
    `Set-DevOpsWikiPage`, `Remove-DevOpsWikiPage` and `Move-DevOpsWikiPage`, the
    helpers `Format-AzDoWikiPagePath` and `ConvertTo-NormalizedWikiPageContent`,
    and the shared `Resolve-AzDoWiki` helper (used to resolve a wiki by name from
    cache, matching `Get-AzDoWiki`'s own lookup, without duplicating it).
  - Added `AzDoTaggingPermission`, `AzDoAnalyticsPermission` and
    `AzDoAnalyticsViewsPermission` (#90), three project-scoped ACL permission
    resources modeled on `AzDoProjectPermission`: `AzDoTaggingPermission` controls
    who can create work item tags (`Tagging` namespace, token `/{projectId}`),
    `AzDoAnalyticsPermission` controls read/administer/staging access to Analytics
    (`Analytics` namespace, token `$/{projectId}`), and
    `AzDoAnalyticsViewsPermission` controls read/write/delete access to shared
    Analytics views (`AnalyticsViews` namespace, token `$/Shared/{projectId}`).
    None of them hardcode permission bits - each resolves its action names from
    the live security namespace at apply time. Added matching `New-ACLToken` /
    `ConvertTo-FormattedToken` / `Parse-ACLToken` branches and localized token
    patterns for all three namespaces, plus round-trip unit tests, and a unit
    test proving `Parse-ACLToken`'s `Generic` fallback still applies to any
    namespace these changes did not touch. `Ensure = Absent` against a project
    that no longer exists reports `NotFound`, never `Missing`. `New-`/`Set-`/
    `Remove-` throw on a failed converge rather than writing a non-terminating
    error, so a failed `Set()` is never reported as a success.
  - Added `AzDoPipelineAuthorization` (class `119`, [#78](https://github.com/ZanattaMichael/AzureDevOpsDsc/issues/78)),
    a resource managing which pipeline definitions may use a protected resource -
    a service connection, agent queue, variable group, secure file, environment or
    repository - through the `pipelinePermissions` REST API (the "Pipeline
    permissions" tab in the Azure DevOps portal). This is distinct from a
    resource's security-namespace ACLs, which control who may *administer* it, and
    from `AzDoCheckConfiguration`, which gates a run with an approval rather than
    deciding whether a pipeline may reach the resource at all. `AuthorizedPipelines`
    is additive by default; `ExclusiveList` also revokes a pipeline authorized in
    the portal but absent from the list. Added the private API functions
    `Get-DevOpsPipelinePermission` and `Set-DevOpsPipelinePermission`, and the
    helpers `Resolve-AzDoPipelineAuthorizationResource` (name-to-id, including the
    `"{projectId}.{repositoryId}"` composite id `repository` uses) and
    `Resolve-AzDoPipelineAuthorizationTargets` (pipeline folder path to id).
  - Added `BranchName` and `TagName` to `AzDoGitPermission` (#76), letting a
    permission target a single branch's or tag's own ACL
    (`refs/heads/{BranchName}` / `refs/tags/{TagName}`) instead of the
    repository's. The two properties are mutually exclusive and both require
    `RepositoryName`. Added the `GitBranch`/`GitTag` token forms to
    `New-ACLToken`, `ConvertTo-FormattedToken` and `Parse-ACLToken` for the
    `Git Repositories` namespace, addressed by hex/UTF-16LE-encoding each
    `/`-delimited ref segment - the same encoding Azure DevOps itself uses on
    the wire. Fixed the `GitBranch` localized token pattern, which was
    unanchored and matched only a single ref segment, so it silently matched
    unrelated tokens and could not address a branch folder (`release/1.0`).
    Added the shared helpers `Format-AzDoGitRefName` (strips a leading
    `refs/heads/`/`refs/tags/` prefix for comparison) and
    `ConvertTo-GitRefToken` (the encode/decode round trip), with unit tests
    covering non-ASCII branch and tag names.
  - Added `IsTeamAdmin` to `AzDoTeamMember` (#80), granting or revoking the
    "Manage membership" bit on the team's own token (`{ProjectId}\{TeamId}`) in the
    `Identity` security namespace, rather than a hardcoded bit - the namespace's
    `actions` are read from the `SecurityNamespaces` cache each time so a namespace
    revision cannot silently target the wrong permission. `Set-DevOpsTeamAdministrator`
    reads the team's whole ACL first and rewrites only the target member's ACE,
    because a `merge=false` `accesscontrollists` write replaces the entire list for
    that token and would otherwise drop every other member's entry. Removing a
    member always attempts to revoke the ACE first (regardless of the `IsTeamAdmin`
    value supplied), so a removed member is not left administering a team it no
    longer shows up in; a failure to revoke is logged as a warning and does not
    block the removal itself.
  - Added the private API functions `Get-DevOpsTeamAdministrator` and
    `Set-DevOpsTeamAdministrator` behind `AzDoTeamMember`'s `IsTeamAdmin` property.
  - Added `BacklogVisibilities` to `AzDoTeamSettings` (#80), a hashtable of backlog
    category reference names (for example `Microsoft.EpicCategory`) to a boolean,
    applied via `PATCH .../_apis/work/teamsettings`'s `backlogVisibilities`
    dictionary. Drift is only ever reported for the categories the configuration
    states - a category the live team has hidden but the configuration never
    mentions is left alone, matching the "only compare what the configuration
    states" convention. Accepting a backlog *behavior* name (as shown in the
    Backlogs configuration UI) as well as the category reference name is deferred;
    see `docs/ResourceRoadmap.md`.

## [1.1.0] - 2026-09-23

### Added

- AzureDevOpsDscNative
  - Added `AzDoQueryFolder`, a resource managing folders in a project's shared work
    item query tree. Folders are declared in their own right so that queries can
    depend on them, rather than each query creating its own ancestry - which would
    let two queries in the same folder race to create it and make `Test()` results
    depend on apply order. Deleting a query folder in Azure DevOps deletes its whole
    subtree, so removal of a folder that still has children is refused unless
    `AllowRecursiveDelete` is set.
  - Added `AzDoWorkItemQuery`, a resource managing shared work item queries,
    including the WIQL statement, query type, display columns and sort order.
    Changes are applied in place with PATCH rather than by delete-and-recreate,
    because recreating a query changes its id and would silently break any
    dashboard widget, delivery plan or ACL token referencing it. Queries deleted
    earlier are restored from the query recycle bin instead of failing with a name
    conflict.
  - Added the private Queries API functions `Get-DevOpsQuery`, `New-DevOpsQuery`,
    `Update-DevOpsQuery` and `Remove-DevOpsQuery`.
  - Added `AzDoQueryPermission`, a resource managing the ACL on a work item query
    folder via the `WorkItemQueryFolders` security namespace. Permissions are set
    on folders and inherited by the queries beneath them; omitting `QueryPath`
    targets the project's query root. Removing the ACL on the query root is
    refused, since that token has no parent to inherit from.
  - Added `WorkItemQueryFolders` support to `New-ACLToken`, `ConvertTo-FormattedToken`
    and `Parse-ACLToken`, with the token patterns in the localized data files. The
    token addresses folders by GUID (`$/{projectId}/{folderId}/...`); because the
    project id is a GUID too, the folder chain is extracted from the remainder of
    the token so the project is not read as the first folder.
  - Added the helper `ConvertTo-NormalizedWiql`, which makes WIQL drift detection
    work. The Queries API does not return the WIQL it was given - it re-indents,
    re-wraps, re-cases and appends a semicolon - so comparing the raw strings would
    report drift on every `Test()`, forever, even when nothing had changed.
  - Added the helpers `Format-AzDoQueryPath`, which normalizes the several ways a
    query path can be written (backslashes, leading/trailing and doubled separators)
    into one canonical form, and `Resolve-AzDoQueryPath`, which walks a query path
    and collects the id of each segment - the ids that a `WorkItemQueryFolders` ACL
    token is built from.
  - Added `AzDoWIPTagHygiene`, a companion to `AzDoWIPTags` that detects work item
    tags misaligned against a canonical vocabulary (`Bugfix` beside `Bug`,
    `frontend` beside `Frontend`, `Tech-Debt` beside `Tech Debt`) and corrects them
    by renaming the tag - Azure DevOps merges a tag into an existing one on rename
    and re-tags every affected work item, so a correction costs one API call per
    tag rather than one per work item. Because a merge is irreversible and
    project-wide, the resource defaults to `RemediationAction = 'Report'`, where
    `Test()` reports drift and `Set()` lists the misalignments without changing
    anything. Tags differing only in digits (`Sprint1`/`Sprint2`, `FY24`/`FY25`)
    are never merged at any threshold, tags already in the vocabulary are never
    touched, and `MaxAutoCorrections` caps how much a misconfigured vocabulary can
    rewrite in one run.
  - Added the private API function `Update-WITTags` (tag rename/merge) and the
    helper `Get-AzDoTagMisalignment`, the pure matching logic behind the resource.
  - Added `AzDoSecureFile`, a resource managing the secure files a project makes
    available to its pipelines (certificates, keystores, provisioning profiles).
    Azure DevOps never returns a secure file's content, so `Test()` confirms the
    file exists and its properties match but cannot detect content drift; set
    `ForceUpload` to replace the content on every run. Since the API cannot update
    content in place, `ForceUpload` deletes and re-uploads, which changes the
    file's id - so any permission granted against the old id has to be re-applied.
  - Added `AzDoSecureFilePermission`, managing a secure file's ACL in the `Library`
    security namespace, and extended the `Library` ACL token with the
    `SecureFile/{id}` segment across `New-ACLToken`, `ConvertTo-FormattedToken` and
    the localized token patterns.
  - Fixed `Get-AzDoVariableGroupPermission`: its project-root Library filter matched
    any token without a variable group segment, which now also matches a secure
    file's token. The filter excludes secure file tokens explicitly.
  - Added the private API functions `List-DevOpsSecureFiles`, `New-DevOpsSecureFile`,
    `Update-DevOpsSecureFile` and `Remove-DevOpsSecureFile`, and a `LiveSecureFiles`
    cache type.
  - Added `AzDoPipelineFolder`, a resource managing the pipeline (build) folder tree.
    Paths are backslash-delimited and normalized, so the several ways a folder path
    can be written are one desired state. Deleting a pipeline folder deletes every
    definition beneath it, so removal is refused unless `AllowRecursiveDelete` is
    set - and refused as well when emptiness cannot be established, rather than
    treating a failed lookup as "empty".
  - Added `AzDoPipelineFolderPermission`, managing a pipeline folder's ACL in the
    `Build` security namespace, and added the folder token form
    (`{projectId}/{folderPath}`) to `New-ACLToken`, `ConvertTo-FormattedToken`,
    `Parse-ACLToken` and the localized patterns. Previously the `Build` branch
    understood only the definition token form, so folder-level pipeline permissions
    could not be expressed at all - including through `AzDoPipelinePermission`.
  - Added the helper `Format-AzDoPipelineFolderPath` and the private API functions
    `List-DevOpsPipelineFolders`, `New-DevOpsPipelineFolder`,
    `Update-DevOpsPipelineFolder`, `Remove-DevOpsPipelineFolder` and
    `Get-DevOpsPipelineDefinitionsInFolder`.
  - Added `AzDoGroupEntitlement`, a resource managing group licensing rules - the
    access level applied to every member of a group. `AzDoUserEntitlement` assigns
    a level one user at a time, which does not scale to an organization. Changing
    the level re-licenses the group's members; removing the rule removes nobody
    from the organization, only what the rule granted them.
  - Added `AzDoServicePrincipalEntitlement`, managing service principals and
    managed identities as organization members. Identity is matched by Microsoft
    Entra object id rather than display name, since names are neither unique nor
    stable and a rename would otherwise cause a duplicate to be created. The
    endpoint is a preview API; when an organization does not expose it, the lookup
    reports the entitlement as absent rather than failing the configuration.
  - Added `AzDoPicklist`, a resource managing picklists - the allowed values behind
    picklist-typed custom fields. Picklists are organization-scoped, so one list
    backs fields across processes. Items are replaced wholesale because the update
    endpoint takes the complete list; removing a value does not rewrite work items
    that already carry it, so they keep a value that then fails validation on the
    next edit. The list type is fixed at creation and a mismatch is reported rather
    than silently recreating the list.
  - Added `AzDoProcessWorkItemType`, managing custom and inherited work item types
    on an inherited process. Only inherited processes can be customized; naming a
    system process (Agile, Scrum, Basic, CMMI) is reported with that reason instead
    of failing against the API. Removal is destructive in two different ways - a
    custom type takes its work items with it, an inherited type discards this
    process's customizations - so both require `AllowDestructiveRemove`, with
    `IsDisabled` offered as the reversible alternative.
  - Added the helper `Resolve-AzDoProcessWorkItemType`, which resolves a process and
    work item type and enforces the "system processes are read-only" rule in one
    place, and the private API functions for picklists and process work item types.
  - Added `AzDoProcessField`, managing fields on a work item type. A field exists at
    two levels and the resource manages the second: the definition (name and type)
    is organization-scoped and shared by every work item type using the field, so
    changing it would change the field everywhere; what is per-type is required,
    default value and read-only. A new custom field's reference name is assigned by
    Azure DevOps and cannot be chosen, so fields are matched by display name and the
    reference name is read back. Removing a field detaches it rather than deleting
    it - the data on existing work items is retained.
  - Added `AzDoProcessState`, managing custom workflow states. A state's category
    (`Proposed`, `InProgress`, `Resolved`, `Completed`, `Removed`) is what boards and
    Analytics reason about, and it cannot be changed after creation: a mismatch is
    reported as an error rather than as drift, since recreating the state would
    strand every work item currently in it. Only custom states can be removed, and
    work items in a removed state keep a value that then fails validation.
  - Added the private API functions for process fields and states.
  - Added `AzDoProcessRule`, managing conditional rules on a work item type.
    Conditions and actions are passed through as the API models them rather than
    wrapped, because the vocabulary is large and grows between API versions. Drift
    detection normalizes both sides first: a configuration supplies hashtables and
    the API returns objects, and the API fills in keys the configuration omitted, so
    a raw comparison would report drift on every `Test()`. Inherited rules cannot be
    deleted, only disabled.
  - Added `AzDoProcessBehavior`, associating a work item type with a backlog level.
    This is usually the missing step when a newly created custom work item type
    appears to do nothing - without a behavior association it shows up on no backlog
    and no board. A behavior that does not exist on the process is reported as a
    configuration error rather than as a missing association.
  - Added the helper `ConvertTo-NormalizedRuleClause` and the private API functions
    for process rules and behaviors.
  - Added the private API functions `Get-DevOpsGroupEntitlement`,
    `New-DevOpsGroupEntitlement`, `Update-DevOpsGroupEntitlement`,
    `Remove-DevOpsGroupEntitlement` and their service principal equivalents. Both
    update endpoints take JSON Patch rather than a plain object.
  - Added `docs/ResourceRoadmap.md`, a verified backlog of resources still to be
    added to the module, reconciling the phased plan in issue #59 against the code.
  - Added `Get-DevOpsDescriptorIdentityBatch`, which resolves many subject
    descriptors to their ACL identities in as few `_apis/identities` calls as the
    URI will carry. Batches are packed by URI length rather than by a fixed count,
    since a subject descriptor ranges from around forty characters for a built-in
    group to well over a hundred for an AAD-backed user. A batch that fails is
    retried one descriptor at a time, so a single unresolvable identity no longer
    costs the whole batch.

### Changed

- Documentation
  - `docs/ResourceRoadmap.md` brought back in line with `main`. The 16 resources
    merged in #62 (classes `101`-`116`) were still written up as unbuilt work, and
    the coverage counts in section 1 predated them. Shipped sections are now marked
    as such and kept as the design record, with the points where the implementation
    diverged from the plan called out; the ACL token table records the shapes
    actually produced by `ConvertTo-FormattedToken`; and the order of work is
    rewritten around what is genuinely left.
- AzureDevOpsDscNative
  - The ten permission resources that still formatted a whole security namespace
    before narrowing to one token now discard the ACLs they cannot be interested in
    first, matching what `Get-AzDoProjectPermission` and `Get-AzDoProcessPermission`
    already did. `ConvertTo-FormattedACL` resolves every ACE through `Find-Identity`,
    which costs an API round trip for each descriptor that is not already cached, so
    formatting an entire namespace only to keep a single token was where the time
    went. The resources changed are `AzDoGitPermission`, `AzDoAreaPermission`,
    `AzDoPipelinePermission`, `AzDoEnvironmentPermission`,
    `AzDoServiceConnectionPermission`, `AzDoVariableGroupPermission`,
    `AzDoAgentPoolPermission`, `AzDoQueryPermission`, `AzDoSecureFilePermission` and
    `AzDoPipelineFolderPermission`.

    This is not a rare path. Each of these lookups asks the API for one token first
    and falls back to the full namespace when that returns nothing - and nothing is
    exactly what the API returns once a resource's permissions revert to inherited,
    which is the steady state. In the integration suite three `Test()` calls in that
    state accounted for 3900 of the 6749 seconds Pester spent, 58% of the run.

    Where a namespace's token pattern is anchored the filter is an exact token match,
    so it can only drop what the existing parsed filter would have dropped anyway.
    The `CSS` area paths, work item query folders and pipeline folder paths are not
    addressed by an anchored exact token, so those three filter conservatively - on
    the identifiers, or through the same `Format-AzDoPipelineFolderPath`
    normalization the parsed filter applies - and leave the parsed filter as the
    authority on what is kept.
  - `Get-AzDoGitPermission`, `Get-AzDoAreaPermission` and `Get-AzDoQueryPermission`
    no longer return `NotFound` when no ACL exists for the token they asked about.
    An absent ACL is a valid state, not a missing resource - it is what the API
    returns once permissions revert to inherited - and `NotFound` tells the base
    class `Ensure` is `Absent`, which skips `Set` and leaves the resource unable to
    apply permissions to an object that has none yet. The empty list now reaches
    `Test-ACLListforChanges`, which reads "none desired, none present" as
    `Unchanged` and "some desired, none present" as `Changed`.
  - `AzDoAPI_7_IdentitySubjectDescriptors` now resolves every group, user and service
    principal descriptor in one batched pass instead of one API call per identity.
    This was the most expensive cache initializer in the module by a wide margin: an
    organization with a few hundred identities paid a few hundred sequential round
    trips on every full cache refresh, and the round trip, not the work, was the cost.
    All three caches are resolved together rather than one at a time, so groups, users
    and service principals share batches instead of each leaving a part-full final
    request. A descriptor the API does not answer for now leaves an empty `ACLIdentity`
    rather than aborting the refresh - `Find-Identity` backfills it lazily on first use.
  - Reorganized the resource tables in `README.md`: process customization now has its
    own section with the resources in declaration order, since seven of them had
    accumulated inside "Boards and work items". Corrected the documentation section,
    which still referred to the module by its pre-rename name, and linked
    `docs/ResourceRoadmap.md` as the plan of record.
  - Updated the resource documentation for behaviour that changed:
    `AzDoPipelinePermission` now records that it targets definitions and points at
    `AzDoPipelineFolderPermission` for folders (which previously could not be
    expressed at all), and `AzDoVariableGroupPermission` documents that the `Library`
    namespace is shared with secure files and how the project-root token is
    distinguished from both.
  - Added cross-references where a resource is half of a pair: `AzDoWIPTags` to
    `AzDoWIPTagHygiene`, `AzDoProcess` to the six process customization resources,
    `AzDoUserEntitlement` to the group and service principal equivalents, and
    `AzDoSecurityNamespacePermission` to a table of the namespaces that now have
    dedicated resources.
  - Added runnable examples for `AzDoProcess`, `AzDoProcessPermission`,
    `AzDoUserEntitlement`, `AzDoServiceHook` and `AzDoPipelineSettings`, which had
    documentation pages but no `source/Examples/Resources/<Name>/` folder. Every
    resource now has one.
  - Corrected `CLAUDE.md`, which had drifted: three of the five enum tables were wrong
    (`DSCGetSummaryState` was missing `Renamed` and `Missing` and had `Error` at the
    wrong value, `RequiredAction` listed a `NoChange` member that does not exist, and
    `TokenType` listed two of its six values), `AzDoIterationPermission` and
    `AzDoPipelinePermission` were labelled as using the `CSS` namespace when they use
    `Iteration` and `Build`, and the deployed module path and expected test counts
    predated the rename. Added the resource conventions, the Linux test baseline and
    the gotchas this work surfaced.

### Fixed

- AzureDevOpsDscNative
  - Fixed every live `dsc resource get/set/test` call in the DSC v3 integration
    suite failing with `Cannot convert the "System.Object[]" value ... to type
    "System.Management.Automation.PSModuleInfo"` - 25 failures across the
    `AzDoGitRepository`, `AzDoProject` and `AzDoProjectGroup` suites, while
    discovery (`dsc resource list`) stayed green. `dsc.exe` runs the PowerShell
    adapter in a child `pwsh` it launches itself, and a `pwsh` started from a
    parent that is not PowerShell prepends the default module directories to
    whatever `PSModulePath` it inherited. The runner's profile directory - which
    holds a hand-installed `DscResource.Common` and whatever
    `scripts/redeploy-module.ps1` last deployed - therefore came back inside the
    adapter's session, ahead of the built module, no matter what the workflow set
    `PSModulePath` to. The adapter imports the built module by `.psm1` path, and
    the first command only the other copy exports auto-loads it as a second module
    of the same name; `Invoke-DscCacheRefresh`'s fast path then hands
    `Get-Module -Name`'s array to a `[PSModuleInfo]` parameter and throws. Listing
    survived because the slow path it takes de-duplicates by version. The workflow
    now moves conflicting profile-scope and machine-scope copies aside for the
    duration of the job and restores them in an `always()` step, and re-asks the
    single-copy question in a `pwsh` launched through `cmd.exe` - a native parent,
    as `dsc.exe` is - so the assertion checks the path the adapter actually sees
    rather than the one this job controls.
  - Fixed the DSC v3 integration workflow failing its own duplicate-module
    assertion before any test ran, with `Module 'DscResource.Common' resolves
    from 2 locations`. The workflow installed Pester with `-Scope CurrentUser`,
    which puts it in the self-hosted runner's profile module directory - and that
    directory also carries a hand-installed `DscResource.Common`, so keeping it on
    `PSModulePath` for Pester's sake handed `DscResource.Common` a second location
    alongside the copy bundled in the built module. `integration-tests.yml` already
    solved this by saving Pester to `./output/TestModules` and dropping the profile
    directory from the path; `integration-tests-v3.yml` now does the same, and
    checks Pester 5 is still resolvable on the rewritten path rather than letting
    `Invoke-V3Tests.ps1` fail its `#Requires` later.

## [1.0.0] - 2026-09-04

### Changed

- AzureDevOpsDscNative
  - Updated the `Dsc.PipelineRunner` documentation in `USAGE.md` and the
    "Pipeline runner initialization" example in every resource doc under
    `source/Examples/Resources` (published to the GitHub wiki on release) to
    match the latest `Dsc.PipelineRunner` release: `Invoke-AzDoLCM` is now
    `Invoke-DscPipelineRunner` (an Azure DevOps back-compat shim) or, for new
    integrations, the provider-agnostic `Invoke-DscRunner`. The
    `ConfigurationDirectory` and `ConfigurationUrl` parameters were renamed to
    `exportConfigDir` and `ConfigurationSourcePath`, and the cache directory
    environment variable is now `PIPELINERUNNER_CACHE_DIRECTORY` (with
    `AZDODSC_CACHE_DIRECTORY` retained as a back-compat alias).
  - The integration-test release gate now differentiates between a full release
    and a prerelease. A full release tag (`vX.Y.Z`) still requires every
    integration test to pass; a prerelease tag (`vX.Y.Z-<suffix>`) passes
    `allowFailures=true` to the integration workflow, so individual test failures
    are logged as warnings but the release still proceeds - preview builds can
    ship despite flaky or in-progress tests. Setup and infrastructure failures
    (Pester missing, module not resolving, no test result at all) still fail the
    gate in both modes, so a broken environment cannot silently pass. Implemented
    by an `-AllowFailures` switch on `Invoke-Tests.ps1` and an `allowFailures`
    input on `integration-tests.yml` that `publish.yml` sets from the tag.
  - Made the integration test suite a hard release gate. `publish.yml` is now
    split into `validate`, `integration-tests` and `publish` jobs, where
    `publish` depends on `integration-tests`; the integration job calls
    `integration-tests.yml` as a reusable workflow (rather than duplicating it)
    and builds the exact version being released. No GitHub Release and no
    PowerShell Gallery package is produced unless every integration test passes.
    The integration job runs as an ordinary Actions job on the self-hosted
    `AZDO-AGENT` runner - it does not use a GitHub Environment, so there is no
    deployment record or manual approval gate, and `AZURE_DEVOPS_PAT` and
    `AzureDevOpsOrg` must be repository-level rather than Environment-scoped.
  - Reworked the release process so that a released version has exactly one
    source of truth - the git tag. `publish.yml` now also verifies the tag is
    contained in `main` before releasing, accepts prerelease tags of the form
    `vX.Y.Z-preview0001`, and runs the `docs` tasks during packaging so the
    published package ships conceptual help. The `moduleVersion` in the module
    manifest and `next-version` in `GitVersion.yml` are documented as build
    fallbacks and brought into agreement with each other.
  - Added a changelog roll-over step to `publish.yml`
    (`Create_ChangeLog_GitHub_PR`), so a release converts the `[Unreleased]`
    section into a versioned one instead of carrying its entries into the next
    release.
  - Moved `Publish_GitHub_Wiki_Content` out of the `publish` task chain in
    `build.yaml` and into a separate non-blocking step, so a wiki failure can no
    longer fail a release whose Gallery package has already been published.
  - Added a `docs` step to `build.yml` so documentation generation is exercised
    on every push and pull request rather than for the first time during a
    release.
  - Documented the full release procedure and required repository secrets in
    `CONTRIBUTING.md`, and corrected the `Releases` section of `README.md`,
    which described an automatic preview release on every merge to `main` that
    this fork's workflows never performed.
- AzureDevOpsDsc
  - Enabled integration tests against https://dev.azure.com/azuredevopsdsc/ (see
    comment https://github.com/dsccommunity/AzureDevOpsDsc/issues/9#issuecomment-766375424
    for more information).
  - Updated pipeline file `RequiredModules.ps1` to latest pipeline pattern.
  - Updated pipeline file `build.yaml` to latest pipeline pattern.
  - Updated pipeline file `azure-pipelines.yml` to use correct images (hosted runners)
    and correct task for artifacts.
  - Enhanced Authentication Mechanisms.
    The classes have been refactored to accommodate a variety of authentication methods.
    This refactoring allows the system to support multiple authentication
    protocols, enhancing security and providing flexibility in integrating with
    different identity providers.
  - Added LookupResult Property to classes. A new property, LookupResult,
    has been introduced to the classes. This addition enables the classes to
    efficiently store and retrieve lookup results, improving data handling
    capabilities and streamlining processes that depend on quick access
    to these results.
  - Added [DSCGetSummaryState] class. : Introduced an additional class,
    [DSCGetSummaryState], which serves to represent the changes that have been detected.
  - The Get() and Test() methods have undergone a redesign.
    The Get-* commands now efficiently retrieve and identify complex changes,
    which are then depicted within the [DSCGetSummaryState] class.
- AzDevOpsProject
  - Added a validate set to the parameter `SourceControlType` to (for now)
    limit the parameter to the values `Git` and `Tfvc`.
  - Update comment-based help to remove text which the valid values are
    since that is now add automatically to the documentation (conceptual
    help and wiki documentation).
- Update build.yaml tests reference:
  - Added: ./azuredevopsdsc.common.tests.ps1
  - Added: ./azuredevopsdsc.tests.ps1
- Repository Updates
  - Update repository files to latest versions.
    - Resolve-Dependency
    - build.yml
    - Sampler files
    - azure-pipelines

### Added

- AzureDevOpsDscNative
  - Added a `/run-azuredevopsdscnative` skill (`.claude/skills/run-azuredevopsdscnative/`)
    with a self-contained driver script for running the Common unit suite
    headless on Linux from a clean container. Installs PowerShell 7 if missing,
    side-loads Pester 5.7.1 from `api.nuget.org` when PowerShell Gallery is
    unreachable, runs the bootstrap, and exits non-zero on test failure. Does
    not run the Classes suite (needs a built module) or the build (needs
    PSGallery-hosted Sampler/ModuleBuilder) or integration tests (need the
    self-hosted runner and a live org).
  - Added a DSC v3 integration test suite under `tests/Integration/V3/`, run by
    `Invoke-V3Tests.ps1` alongside the existing v2 suite on the self-hosted
    runner. It exercises `AzDoProject`, `AzDoGitRepository` and
    `AzDoProjectGroup` end to end through the `dsc` CLI and the PowerShell
    adapter, rather than through `Invoke-DscResource`, so the DSC v3 path is
    covered by CI. The adapter type is resolved at runtime -
    `Microsoft.Adapter/PowerShell` on DSC 3.2.0 and later, falling back to the
    deprecated `Microsoft.DSC/PowerShell` on an older CLI - and can be pinned
    with the `DSC_V3_ADAPTER` environment variable. The runner reports
    pass/fail counts and exits non-zero on failure, and honours the same
    `-AllowFailures` switch as the v2 runner, so a prerelease is not blocked by
    an in-progress v3 test.
  - Added `.github/workflows/integration-tests-v3.yml`, a standalone workflow
    for the DSC v3 suite. It is kept separate from `integration-tests.yml`
    deliberately: the v2 suite takes the better part of an hour, so running v3
    inside it means waiting v2 out to learn anything about v3. Split, the two
    can be dispatched, gated and re-run independently, and since both target the
    same self-hosted runner they queue rather than contend. The workflow builds
    the module, pins `PSModulePath` to that single build, installs the `dsc`
    CLI, runs `Invoke-V3Tests.ps1` and uploads
    `v3-integration-test-results.xml`. `publish.yml` calls it as a second
    release gate beside the v2 gate, with the same prerelease `allowFailures`
    rule, so a release still gates on both suites.
  - Added `tests/Integration/V3/Manifests/DscV3Manifests.tests.ps1`, covering the
    DSC v3 adapted resource manifests that `build.ps1 -Tasks dscv3` generates.
    Nothing was checking them, and their failure mode is silent:
    `DscResource.Authoring` derives each property's JSON schema type from the
    AST type name, which yields `System.Boolean` for this module's convention
    rather than the `bool` its type map expects, so the property quietly falls
    back to `"string"`. `Fix_DscAdaptedResourceManifestTypes` repairs that after
    generation - 25 of the 49 manifests need it - but if that task stops running
    or stops matching, every boolean and numeric property becomes a string again
    and the build still goes green. The suite asserts a manifest exists for every
    `[DscResource()]` class, that each declares the right type and the built
    module version, that every property's schema type matches the type its class
    declares, that no configurable `[DscProperty()]` is missing, that the
    combined manifest list agrees with the individual files (they are generated
    and patched separately, so they can drift), and that the `dsc` CLI can
    actually discover the resources through the adapter. Class shapes are read
    from the built module's AST, including inherited properties, so the checks do
    not need a DSC host able to load the module.
- AzureDevOpsDsc
  - Added DSC v3 support: all 49 class-based DSC resources now declare `Set()`
    and `Test()` directly (delegating to `AzDevOpsDscResourceBase`) instead of
    relying on pure inheritance, so both the `Microsoft.Adapter/PowerShell`
    runtime adapter and `DscResource.Authoring`'s manifest generator correctly
    detect `get`/`set`/`test` capabilities instead of only `get`.
  - Added a `dscv3` build workflow (`Create_DscAdaptedResourceManifests`,
    `Create_DscResourceManifestsList` from `DscResource.Authoring`) that
    generates DSC v3 adapted resource manifests for every resource into the
    built module output, and wired it into `pack`.
  - Renamed the module from `AzureDevOpsDsc` to `AzureDevOpsDscNative` for
    publishing under this fork, since PowerShell Gallery names are globally
    unique and this repo doesn't own the existing `AzureDevOpsDsc` listing.
  - Added GitHub Actions workflows: `build.yml` (build + generate DSC v3
    manifests as CI artifacts on every push/PR), `unit-tests.yml` (runs the
    Classes and Common unit test suites), and `publish.yml` (tag-triggered
    release: builds, re-runs both test suites as a release gate, packages the
    module, and publishes a GitHub Release plus - once a Gallery API key is
    configured - PowerShell Gallery).
  - Updated pipeline files to support change of default branch to main.
  - Added GitHub issue templates and pull request template
  ([issue #1](https://github.com/dsccommunity/AzureDevOpsDsc/issues/1))
  - Added the `AzDevOpsProject`, DSC Resource
  - Fixed non-terminating, integration tests ([issue #18](https://github.com/dsccommunity/AzureDevOpsDsc/issues/18))
  - Increased Azure DevOps, API timeout to 5 minutes to allow for busy/slow API
    operations ([issue #25](https://github.com/dsccommunity/AzureDevOpsDsc/issues/25)).
  - Updated contextual help ([issue #5](https://github.com/dsccommunity/AzureDevOpsDsc/issues/5)).
  - Removed `Classes` directory from being output in packaged module ([issue #10](https://github.com/dsccommunity/AzureDevOpsDsc/issues/10)).
  - Removed `Examples` directory from being output in packaged module ([issue #11](https://github.com/dsccommunity/AzureDevOpsDsc/issues/11)).
  - Moved 'Ensure' and 'RequiredAction' enums into 'Enum' directory and out of
    'prefix.ps1' ([issue #12](https://github.com/dsccommunity/AzureDevOpsDsc/issues/12)).
  - Added pipeline support for publish markdown content to the GitHub repository
    wiki ([issue #15](https://github.com/dsccommunity/AzureDevOpsDsc/issues/15)).
    This will publish the markdown documentation that is generated by the build pipeline.
  - Added new source folder `WikiSource`. Every markdown file in the folder
    `WikiSource` will be published to the GitHub repository wiki. The markdown
    file `Home.md` will be updated with the correct module version on each
    publish to gallery (including preview).
  - CodeCov integration.
- Added Resources:
  - AzDoGroupPermission
  - AzDoOrganizationGroup
  - AzDoProjectGroup
  - AzDoGroupMember
  - AzDoGitRepository
  - AzDoGitPermission
  - AzDoTeamSettings
  - AzDoArtifactFeedSettings
  - AzDoArtifactFeedView
  - AzDoProcess
  - AzDoProcessPermission
  - AzDoAgentPool
  - AzDoAgentPoolPermission
  - AzDoAgentQueue
  - AzDoAreaNodes
  - AzDoAreaPermission
  - AzDoArtifactFeed
  - AzDoArtifactFeedPermission
  - AzDoAuditStream
  - AzDoBranchPolicy
  - AzDoCheckConfiguration
  - AzDoDeploymentGroup
  - AzDoEnvironmentApproval
  - AzDoEnvironmentPermission
  - AzDoExtension
  - AzDoIterationNodes
  - AzDoIterationPermission
  - AzDoNotificationSubscription
  - AzDoOrganizationSettings
  - AzDoPipeline
  - AzDoPipelineEnvironment
  - AzDoPipelinePermission
  - AzDoProject
  - AzDoProjectPermission
  - AzDoProjectServices
  - AzDoRepositorySettings
  - AzDoSecurityNamespacePermission
  - AzDoServiceConnection
  - AzDoServiceConnectionPermission
  - AzDoTaskGroup
  - AzDoTeam
  - AzDoTeamMember
  - AzDoVariableGroup
  - AzDoVariableGroupPermission
  - AzDoWIPTags
  - AzDoWiki
  - AzDoUserEntitlement
  - AzDoServiceHook
  - AzDoPipelineSettings
- AzureDevOpsDsc.Common
  - Added New-AzDoAuthenticationProvider. This is invoked prior to the resource invocation.
  - Added 'wrapper' functionality around the [Azure DevOps REST API](https://docs.microsoft.com/en-us/rest/api/azure/devops/)
  - Added Supporting Functions for Azure Managed Identity.
- Added Unit Testing to AzureDevOpsDsc.Common

### Fixed

- AzureDevOpsDscNative
  - Fixed `Find-Identity` throwing `You cannot call a method on a null-valued
    expression` when a cached organization group has a null or empty
    `principalName`. The principalName group filter called `.replace()` on the
    value unguarded, which aborted every ACL resolution
    (`Get-AzDo*Permission` -> `ConvertTo-ACL` -> `ConvertTo-ACEList` ->
    `Find-Identity`) and failed all permission resources. A malformed group can
    never be the target of a principalName search, so it is now excluded from that
    filter. This surfaced once the `AzDoAPI_7_IdentitySubjectDescriptors` fix below
    stopped the cache refresh aborting early, letting such a group reach
    `Find-Identity`.
  - Fixed `AzDoAPI_7_IdentitySubjectDescriptors` throwing `Cannot bind argument to
    parameter 'SubjectDescriptor' because it is an empty string` when an
    organization group, user, or service principal has an empty descriptor. The
    mandatory-parameter bind aborted the entire cache refresh, and with it any
    `AzDoProject` Set/Test that triggered it (3 integration test failures). Each
    identity loop now skips entries with no descriptor, which cannot be resolved
    anyway ([issue #43](https://github.com/ZanattaMichael/AzureDevOpsDsc/issues/43)).
  - Fixed `New-WITTags` so a `Set` that has returned guarantees the created tags
    are observable. Azure DevOps creates tags only as a side effect of a work item
    and the `/wit/tags` list is eventually consistent, so adding several tags and
    immediately testing could report not-in-desired-state
    (`AzDoWIPTags` "add and remove multiple tags"). The function now confirms the
    new tags are listable, with a short time-boxed retry, before returning
    ([issue #44](https://github.com/ZanattaMichael/AzureDevOpsDsc/issues/44)).
  - Fixed the Integration Tests workflow, which could never have run the suite.
    Three independent blockers, all masked until `Invoke-Tests.ps1` was made to
    report failures. (1) The self-hosted runner does not ship Pester 5 while
    `Invoke-Tests.ps1` declares a `#Requires` for it - this was the only one of the
    three workflows with no `Install Pester` step. (2) The workflow put only
    `./output` on `PSModulePath` when the built module lives at
    `output/builtModule/<Module>/<Version>` with its nested modules one level
    further down, so `Initalize-TestFramework.ps1` could not import
    `AzureDevOpsDsc.Common`. (3) Once those directories were added, several modules
    resolved from more than one location - `DscResource.Common` from both the built
    module's bundled `Modules` folder and `output/RequiredModules`, plus stale
    hand-deployed copies under `C:\Temp\DSCModule` on the runner - which made
    `Get-Module` return an array and DSC's `GetResourceFromKeyword` throw
    `Cannot convert System.Object[] to PSModuleInfo` inside every `Invoke-DscResource`,
    failing all 381 tests. `PSModulePath` is now set to exactly one copy of each
    module and the step asserts single-location resolution before the suite starts.
  - Fixed `tests/Integration/Invoke-Tests.ps1`, which called `Invoke-Pester`
    without `PassThru` and never inspected the result. The script always exited
    `0`, so a run with failing integration tests was indistinguishable from a
    passing one and the Integration Tests workflow reported success regardless.
    It now returns a non-zero exit code when any test fails, after the post-run
    teardown so a failing run still cleans up after itself.
  - Renamed every functional reference to the module from `AzureDevOpsDsc` to
    `AzureDevOpsDscNative` (347 across 181 files): `Import-DscResource
    -ModuleName` and `Invoke-DscResource -ModuleName` in all examples, the
    `type: AzureDevOpsDsc/<Resource>` entries in the DSC v3 configuration
    documents, and the resource references in the wiki source. These named a
    module that is not installed under that name, so the examples as published
    could not run. References to the nested `AzureDevOpsDsc.Common` module, the
    historical changelog entries, and the upstream fork attribution in
    `README.md` and `SECURITY.md` are deliberately unchanged.
  - Retargeted the `AzDevOpsProject` examples onto `AzDoProject`, the resource
    that actually exists, and renamed the example directory to match. They were
    the only project examples in the repository and documented the same phantom
    resource that was removed from `DscResourcesToExport`.
  - Corrected repository URLs that pointed at the upstream project: the issues
    and changelog links in `source/WikiSource/Home.md`, and the `.LINK` entries
    in `041.AzDoGitPermission.ps1` and `Get-CacheObject.ps1` now point at this
    fork. The fork-attribution links in `README.md` and `SECURITY.md`, and the
    historical `dsccommunity` issue links in this changelog, correctly still
    point upstream.
  - Fixed `Set-OutputDirAsModulePath` in the unit test helpers, which added a
    hardcoded `output\AzureDevOpsDsc\0.0.0\Modules` path to `PSModulePath` -
    wrong module name, a version that has never existed, and predating the
    `builtModule` subdirectory, so it never resolved. The path is now globbed
    from the built module output, the same fix applied to the `PreLoad` task.
  - Fixed the `docs` build task, which failed with `Cannot index into a null
    array` and broke the Build workflow. The comment-based help in
    `042.AzDoAreaPermission.ps1` and `043.AzDoIterationPermission.ps1` used a
    `.METHOD` keyword, which PowerShell's help parser does not recognise - it
    rejects the entire help block and `GetHelpContent()` returns `$null`, which
    `DscResource.DocGenerator`'s `New-DscResourcePowerShellHelp` then indexes
    into. The method documentation is folded into `.NOTES` instead, and the
    placeholder `<link to the GitHub repository>` in both `.LINK` sections is
    replaced with the actual repository URL. All 49 resource classes now produce
    conceptual help.
  - Removed `AzDevOpsProject` from `DscResourcesToExport`. No class, MOF schema,
    or any other implementation of that resource exists - it is a leftover from
    the upstream module - so the manifest advertised 50 resources while shipping
    49, and the Gallery listing would have claimed a resource that could never
    be found by `Get-DscResource`. Also added a missing comma after
    `AzDoProcessPermission` in the same list.
  - Removed the `build-publish.yml` workflow. It triggered on the same version
    tags as `publish.yml`, so every release ran two competing publishes. Its
    publish job could never succeed - it looked for the built module at
    `output/AzureDevOpsDsc`, a path that predates the rename to
    `AzureDevOpsDscNative` and the move to `output/builtModule` - and had it
    succeeded it would have published version `0.0.2` regardless of the tag,
    used a different Gallery secret name, and bypassed the unit test gate. It
    also built the module a third redundant time on every pull request.
  - Fixed the `PreLoad` build task, which added a hardcoded
    `output/AzureDevOpsDsc/0.0.1/Modules` path to `PSModulePath`. Neither the
    module name nor the version had been correct since the rename, and the path
    also predates the move to the `builtModule` subdirectory, so the nested
    modules were never actually added. The version cannot be hardcoded at all
    now that it comes from the release tag, so the path is resolved by globbing
    the built module output instead. The task now also adds
    `output/RequiredModules`, and skips paths that do not exist rather than
    adding unusable entries to `PSModulePath`.
  - Fixed an intermittent Pester class-loading race in the Classes unit test
    suite (`Could not find type [X]`) by switching from dot-sourcing raw
    source classes to `using module` against the built module - the Classes
    suite now passes 211/211 deterministically, verified on a cold GitHub
    Actions runner (not just locally).
  - Fixed 29 pre-existing failures in the Common unit test suite that had
    never been visible in CI (the suite was always blocked by the Classes
    suite failing first): a `Write-Error` pattern that becomes terminating
    under this runner's `$ErrorActionPreference` across 17 permission
    functions, a null-array aggregation bug in `List-DevOpsAgentPools`, an
    extension-method resolution issue in `Build-JWTAssertion`, unreliable
    `$LASTEXITCODE` propagation across a Pester mock boundary in
    `Get-AzCliToken`, culture-dependent date parsing in `Test-Date`, a stale
    test assertion in `Test-ACLListforChanges`, several tests missing an
    explicit dependency dot-source, and a mock incompatible with a typed
    parameter in `Get-AzServicePrincipalCertificateToken`. The Common suite
    now passes 1703/1703 (10 intentionally skipped), also verified on CI.
  - Fixed `Wait-DevOpsProject` never observing a completed project, so every
    `AzDoProject` New or Set spent the full ten-attempt poll (50 seconds) before
    returning. Two defects compounded: the `break` statements inside the status
    `switch` broke out of the enclosing `while` rather than the switch, so the
    loop exited on its first iteration through the error branch; and the switch
    only knew the *project* status vocabulary (`creating`/`wellFormed`/`failed`)
    while both callers pass an *operations* URL - `POST /_apis/projects` and
    `PATCH /_apis/projects/{id}` each return a 202 operation reference pointing
    at `/_apis/operations/{id}`, which reports `queued`, `inProgress`,
    `succeeded` or `cancelled` and never `wellFormed`. Every poll therefore fell
    through to `default`, slept, and exhausted its attempts on a project that had
    in fact been created. The switch now matches both vocabularies and no longer
    breaks the loop from inside a case.
  - Fixed `Remove-DevOpsGroup`, `New-DevOpsGroupMember` and
    `Remove-DevOpsGroupMember` failing with `VssInvalidPreviewVersionException`.
    All three defaulted their API version to `Get-AzDevOpsApiVersion -Default`
    (`7.1`), but the graph API is preview-only and rejects a plain `7.1`. They
    now pin `7.1-preview.1`, matching the eleven other graph call sites in the
    module - including `New-`/`Remove-DevOpsTeamMember`, which hit the same
    `/_apis/graph/memberships/` endpoint.
  - Fixed `Refresh-AzDoCache` rebuilding every cache on each call. It now accepts
    a `-CacheType` parameter and runs only the initializers that feed the caches
    named, falling back to a full refresh when a name is unrecognised.
    `New-AzDoProject` and `Set-AzDoProject` now ask for `LiveProjects` alone
    rather than every cache, which is what dominated the DSC v3 integration run
    time: the PowerShell adapter spawns a fresh
    process per `dsc resource` call, so a full refresh was paid on every
    invocation. The initializers are dot-sourced and assign a local `$CacheType`
    of their own, which collided with the new parameter and handed
    `Add-CacheItem -Type` a `[string[]]`; they are now dot-sourced through a
    scriptblock so they get a scope of their own rather than this function's.
  - Fixed the `AzDoTaskGroup` and `AzDoDeploymentGroup` integration tests failing
    against an organization that disables classic pipelines. Task groups and
    deployment groups are classic-pipeline objects, and creating one is refused
    with `400 Bad Request - "The classic pipelines are disabled for this project /
    organization."` whenever the "Disable creation of classic build and release
    pipelines" policy is on - the default for newer Azure DevOps organizations -
    which failed eight tests and, through `publish.yml`, the release gate. Both
    suites now call a new `Enable-TestClassicPipeline` helper, which turns the
    policy off for their own test project through the same two settable fields
    `AzDoPipelineSettings` drives and reads the result back rather than assuming
    the PATCH took effect. Where an organization-level policy pins the setting on
    and the resource cannot be exercised at all, the tests that need to create the
    object report as skipped instead of failing.
- AzDevOpsProject
  - Added description to the comment-based help.
