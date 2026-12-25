# forced command of the tunnel key: write what the remote sent ("hello <user> <pc>") and exit
param([string]$Out)
[IO.File]::WriteAllText($Out, "$(Get-Date -Format s) $env:SSH_ORIGINAL_COMMAND`n")
