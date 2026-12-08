<#
.SYNOPSIS
Forces a full .NET garbage collection after the module has parsed or replaced a credential.

.DESCRIPTION
Parsing a token response, restoring a token from the cache or refreshing an expired token leaves
plaintext copies of the credential in strings the module no longer references. Those strings are
freed by the next garbage collection, and their bytes are overwritten once the runtime hands the
memory out again. Collecting straight away, with compaction, makes that memory reusable sooner and
overwrites part of it as live objects are moved, so the plaintext lingers for less time.

It is best effort, not a guarantee. A collection frees memory, it does not zero it, and nothing
here can reach copies that are still referenced, copies inside Invoke-RestMethod and HttpClient,
or memory that has been freed but not yet reused. See issue #144 for the measurements.

A forced full collection blocks the process for as long as it takes, which grows with the managed
heap (milliseconds in a fresh process, around a second with several hundred megabytes of cache
loaded). It is therefore called only when the credential in use changes - after sign-in, after a
cache restore and after a token refresh - and never once per request.

Set the AZDODSC_DISABLE_SECRET_GC environment variable to 'true' or '1' to skip it.

.OUTPUTS
None.

.EXAMPLE
Invoke-AzDoSecretGarbageCollection
#>
function Invoke-AzDoSecretGarbageCollection
{
    [CmdletBinding()]
    [OutputType([void])]
    param ()

    if ($env:AZDODSC_DISABLE_SECRET_GC -in @('true', '1'))
    {
        Write-Verbose "[Invoke-AzDoSecretGarbageCollection] Skipped: AZDODSC_DISABLE_SECRET_GC is set."
        return
    }

    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()

    # Blocking and compacting, so dead strings in every generation are reclaimed and live objects
    # are moved over part of the space they occupied.
    [System.GC]::Collect([System.GC]::MaxGeneration, [System.GCCollectionMode]::Forced, $true, $true)
    # Objects with finalizers (a SecureString's buffer, response streams) are only released once
    # their finalizer has run, so collect again after the finalizers have finished.
    [System.GC]::WaitForPendingFinalizers()
    [System.GC]::Collect([System.GC]::MaxGeneration, [System.GCCollectionMode]::Forced, $true, $true)

    $stopwatch.Stop()
    Write-Verbose ("[Invoke-AzDoSecretGarbageCollection] Forced garbage collection took {0:N0} ms." -f $stopwatch.Elapsed.TotalMilliseconds)
}
