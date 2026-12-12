@{
    Severity     = @('Error', 'Warning')
    ExcludeRules = @(
        # Console app: the banner and messages are meant for the host.
        'PSAvoidUsingWriteHost',
        # Internal functions, not a public module; dry-run (Phase 2) replaces -WhatIf.
        'PSUseShouldProcessForStateChangingFunctions'
    )
}
