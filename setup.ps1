<#
.SYNOPSIS
    Automated setup script for Karigor Khoj (Windows PowerShell).
.DESCRIPTION
    Sets up Python venv, installs Django dependencies, generates a local .env
    from .env.example (with a random DJANGO_SECRET_KEY if missing), optionally
    creates the PostgreSQL database if configured and psql is available,
    runs Django checks, migrations (including category/skill seeding), tests,
    and runs flutter pub get if Flutter is installed.
#>

$ErrorActionPreference = 'Stop'

$RootDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$BackendDir = Join-Path $RootDir 'karigor_backend'
$FrontendDir = Join-Path $RootDir 'karigor_khoj'
$VenvDir = Join-Path $BackendDir 'venv'
$VenvPython = Join-Path $VenvDir 'Scripts\python.exe'

Write-Host '=== Karigor Khoj Automated Setup (Windows) ===' -ForegroundColor Cyan

# 1. Verify Python
if (-not (Get-Command python -ErrorAction SilentlyContinue)) {
    Write-Error 'Python 3.11+ is required but was not found on PATH.'
}

# 2. Create virtual environment if missing
if (-not (Test-Path $VenvPython)) {
    Write-Host '[1/6] Creating Python virtual environment...' -ForegroundColor Yellow
    python -m venv $VenvDir
} else {
    Write-Host '[1/6] Python virtual environment already exists.' -ForegroundColor Green
}

# 3. Install Python dependencies (skip network if already satisfied)
& $VenvPython -c "import django, rest_framework, rest_framework_simplejwt, corsheaders, django_filters, psycopg, dotenv, PIL, drf_spectacular, google.genai, channels, daphne" 2>$null
if ($LASTEXITCODE -ne 0) {
    Write-Host '[2/6] Installing backend dependencies...' -ForegroundColor Yellow
    & $VenvPython -m pip install -r (Join-Path $BackendDir 'requirements.txt') --quiet
} else {
    Write-Host '[2/6] Backend dependencies already installed.' -ForegroundColor Green
}

# 4. Ensure karigor_backend/.env exists with a generated DJANGO_SECRET_KEY
$EnvFile = Join-Path $BackendDir '.env'
$EnvExample = Join-Path $BackendDir '.env.example'

if (-not (Test-Path $EnvFile)) {
    Write-Host '[3/6] Creating karigor_backend/.env from template...' -ForegroundColor Yellow
    $GeneratedKey = & $VenvPython -c "import secrets; print(secrets.token_urlsafe(50))"
    $Content = Get-Content $EnvExample -Raw
    $Content = $Content -replace 'DJANGO_SECRET_KEY=replace_with_a_strong_random_secret_key', "DJANGO_SECRET_KEY=$GeneratedKey"
    $Content = $Content -replace 'DJANGO_SECRET_KEY=replace_with_a_long_random_secret_key', "DJANGO_SECRET_KEY=$GeneratedKey"
    # Default to SQLite unless user explicitly enables PostgreSQL
    $Content = $Content -replace '(?m)^DB_ENGINE=postgresql', '# DB_ENGINE=postgresql'
    Set-Content -Path $EnvFile -Value $Content -Encoding UTF8
} else {
    $ExistingEnv = Get-Content $EnvFile -Raw
    $Updated = $false
    if ($ExistingEnv -notmatch '(?m)^DJANGO_SECRET_KEY=') {
        Write-Host '[3/6] Appending generated DJANGO_SECRET_KEY to existing .env...' -ForegroundColor Yellow
        $GeneratedKey = & $VenvPython -c "import secrets; print(secrets.token_urlsafe(50))"
        Add-Content -Path $EnvFile -Value "`nDJANGO_SECRET_KEY=$GeneratedKey"
        $Updated = $true
    }
    $DefaultEntries = @(
        @{ Key = 'DJANGO_DEBUG'; Line = 'DJANGO_DEBUG=True' },
        @{ Key = 'DJANGO_ALLOWED_HOSTS'; Line = 'DJANGO_ALLOWED_HOSTS=localhost,127.0.0.1,10.0.2.2,*' },
        @{ Key = 'GEMINI_API_KEY'; Line = 'GEMINI_API_KEY=' },
        @{ Key = 'GEMINI_MODEL'; Line = 'GEMINI_MODEL=gemini-3.5-flash-lite' },
        @{ Key = 'GEMINI_TIMEOUT_MS'; Line = 'GEMINI_TIMEOUT_MS=15000' },
        @{ Key = 'AI_RATE_LIMIT_PER_MINUTE'; Line = 'AI_RATE_LIMIT_PER_MINUTE=20' }
    )
    foreach ($entry in $DefaultEntries) {
        if ($ExistingEnv -notmatch "(?m)^$($entry.Key)=") {
            Add-Content -Path $EnvFile -Value $entry.Line
            $Updated = $true
        }
    }
    if ($Updated) {
        Write-Host '[3/6] Added missing default Django/Gemini keys to existing .env.' -ForegroundColor Yellow
    } else {
        Write-Host '[3/6] karigor_backend/.env already configured.' -ForegroundColor Green
    }
}

# 5. Optional PostgreSQL DB creation if DB_ENGINE=postgresql is active and psql exists
$EnvText = Get-Content $EnvFile -Raw
if ($EnvText -match '(?m)^DB_ENGINE=postgresql' -and (Get-Command psql -ErrorAction SilentlyContinue)) {
    Write-Host '[4/6] Checking PostgreSQL database karigor_khoj...' -ForegroundColor Yellow
    $DbExists = psql -U postgres -tAc "SELECT 1 FROM pg_database WHERE datname='karigor_khoj'" 2>$null
    if ($DbExists -ne '1') {
        psql -U postgres -c "CREATE DATABASE karigor_khoj;" 2>$null
    }
} else {
    Write-Host '[4/6] Using configured database (SQLite dev default unless DB_ENGINE=postgresql).' -ForegroundColor Green
}

# 6. Run Django system check, migrations, and backend tests
Write-Host '[5/6] Running Django checks, migrations, and tests...' -ForegroundColor Yellow
Push-Location $BackendDir
try {
    & $VenvPython manage.py check
    & $VenvPython manage.py makemigrations --check --dry-run
    & $VenvPython manage.py migrate
    & $VenvPython manage.py test
} finally {
    Pop-Location
}

# 7. Flutter dependencies (if Flutter SDK is installed)
if (Get-Command flutter -ErrorAction SilentlyContinue) {
    Write-Host '[6/6] Running flutter pub get...' -ForegroundColor Yellow
    Push-Location $FrontendDir
    try {
        flutter pub get
    } finally {
        Pop-Location
    }
} else {
    Write-Host '[6/6] Flutter SDK not found on PATH; skipped flutter pub get.' -ForegroundColor DarkYellow
}

Write-Host '=== Setup complete! Start ASGI server (HTTP + WebSockets) with: cd karigor_backend; .\venv\Scripts\daphne.exe -b 0.0.0.0 -p 8000 config.asgi:application ===' -ForegroundColor Green
