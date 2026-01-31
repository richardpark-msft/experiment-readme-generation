#!/usr/bin/env pwsh

param(
    [Parameter(Mandatory = $true, HelpMessage = "Path to the README file to validate")]
    [string]$ReadmePath,

    [Parameter(HelpMessage = "Mode of validation (e.g., 'placeholders', 'links'). Defaults to running all checks.")]
    [string]$Mode
)

function CheckForPlaceholders {
    param (    
        [Parameter(Mandatory = $true, HelpMessage = "Path to the README file to validate")]
        [string]$ReadmePath
    )

    $placeholderRegex = '(Azure Template|\(package path\)|aztemplate)'
    
    function PrintMatches {
        param (
            [string]$FilePath,
            [string]$Pattern
        )
        
        $allMatches = Select-String -Path $FilePath -Pattern $Pattern -AllMatches

        if ($allMatches) {
            foreach ($lineMatch in $allMatches) {
                foreach ($match in $lineMatch.Matches) {
                    $line = $lineMatch.LineNumber
                    Write-Error "$ReadmePath`:$line`: Found a placeholder that needs to be replaced with a valid value: '$($match.Value)'"
                }
            }
            
            throw "README validation failed due to presence of placeholders."
        }
    }
}

function ValidateLinks() {
    param (    
        [Parameter(Mandatory = $true, HelpMessage = "Path to the README file to validate")]
        [string]$ReadmePath
    )

    # check if any links have some locale embedded in them - it's a common mistake when you're just
    # copying/pasting URLs from your browser...
    $localeURLs = Select-String -Path $ReadmePath -Pattern 'https://[^.]+\.microsoft.com/en-us(/|$)' -AllMatches

    if ($localeURLs) {
        foreach ($lineMatch in $localeURLs) {
            foreach ($match in $lineMatch.Matches) {
                $line = $lineMatch.LineNumber
                Write-Error "$ReadmePath`:$line`: Found a URL with a locale embedded in it - just remove the locale: '$($match.Value)'"
            }
        }
        
        throw "README validation failed due to URLs with locales in them"
    }
    
    
    # Now we'll check for dead links - we'll use the path to the README.md to figure out the repo root, etc..
    #
    # NOTE: our current repo root might not even be an Azure SDK repo, for instance, if we're just running this out of our
    #  home directory for testing!
    [System.IO.Path]::GetDirectoryName($ReadmePath) | Push-Location
    $GIT_ROOT = git rev-parse --show-toplevel
    Pop-Location

    $verifyLinksScript = [System.IO.Path]::Join($GIT_ROOT, "eng", "common", "scripts", "Verify-Links.ps1")

    pwsh $verifyLinksScript $ReadmePath

    if ($LASTEXITCODE -ne 0) {
        throw "README validation failed due to invalid links."
    }
}


# Verify the file exists
if (-not (Test-Path -Path $ReadmePath)) {
    Write-Error "README file not found: $ReadmePath"
    exit 1
}

Write-Host "Validating README file: $ReadmePath"

try {
    if ($Mode -eq "placeholders") {
        CheckForPlaceholders -ReadmePath $ReadmePath
    }
    elseif ($Mode -eq "links") {
        ValidateLinks -ReadmePath $ReadmePath
    }
    else {
        CheckForPlaceholders -ReadmePath $ReadmePath
        ValidateLinks -ReadmePath $ReadmePath
    }

    Write-Host "README validation passed"
}
catch {
    Write-Error $_.Exception.Message
    exit 1
}
