Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Get-NnueFilename {
    param([string]$symbol)

    if (-not (Test-Path -Path 'evaluate.h')) {
        Write-Error "evaluate.h not found in current directory."
        return $null
    }

    $line = Select-String -Path 'evaluate.h' -Pattern $symbol | Where-Object { $_.Line -match '#define' } | Select-Object -First 1
    if (-not $line) { return $null }

    if ($line.Line -match '(nn-[a-z0-9]{12}\.nnue)') {
        return $matches[1]
    } else {
        return $null
    }
}

function Validate-Network {
    param([string]$filePath)

    if (-not (Test-Path -Path $filePath)) { return $false }

    try {
        $hash = Get-FileHash -Path $filePath -Algorithm SHA256
    } catch {
        Write-Warning "Get-FileHash failed; assuming NNUE files are valid."
        return $true
    }

    $prefix = $hash.Hash.Substring(0,12).ToLowerInvariant()
    $expectedName = "nn-$prefix.nnue"

    if ([IO.Path]::GetFileName($filePath) -ieq $expectedName) {
        return $true
    } else {
        Remove-Item -LiteralPath $filePath -Force -ErrorAction SilentlyContinue
        return $false
    }
}

function Fetch-Network {
    param([string]$symbol)

    $filename = Get-NnueFilename -symbol $symbol
    if (-not $filename) {
        Write-Error "NNUE file name not found for: $symbol"
        return $false
    }

    if (Test-Path -Path $filename) {
        if (Validate-Network -filePath $filename) {
            Write-Output "Existing $filename validated, skipping download"
            return $true
        } else {
            Write-Output "Removing invalid NNUE file: $filename"
        }
    }

    $urls = @(
        "https://tests.stockfishchess.org/api/nn/$filename",
        "https://github.com/official-stockfish/networks/raw/master/$filename"
    )

    foreach ($url in $urls) {
        Write-Output "Downloading from $url ..."
        try {
            Invoke-WebRequest -Uri $url -OutFile $filename -UseBasicParsing -ErrorAction Stop
        } catch {
            Write-Output "Failed to download from $url"
            continue
        }

        if (Test-Path -Path $filename) {
            if (Validate-Network -filePath $filename) {
                Write-Output "Successfully validated $filename"
                return $true
            } else {
                Write-Output "Downloaded $filename is invalid"
                continue
            }
        }
    }

    Write-Error "Failed to download $filename"
    return $false
}

$ok1 = Fetch-Network -symbol 'EvalFileDefaultNameBig'
$ok2 = Fetch-Network -symbol 'EvalFileDefaultNameSmall'

if (-not ($ok1 -and $ok2)) {
    exit 1
}
