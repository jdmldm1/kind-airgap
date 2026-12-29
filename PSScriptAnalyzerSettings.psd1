@{
    Severity     = @('Error', 'Warning')
    # Interactive console scripts: Write-Host gives colored progress output and is not meant for the pipeline.
    ExcludeRules = @('PSAvoidUsingWriteHost')
}
