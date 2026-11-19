
$ErrorActionPreference = 'Stop'

# ==========================================
# CONFIGURACION GENERAL
# ==========================================

$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path

Set-Location $ProjectRoot

Write-Host "`n=== COMPILANDO GUERREROS FIT ===" -ForegroundColor Cyan


# ==========================================
# 1. COMPROBAR NODE.JS
# ==========================================

Write-Host "`n=== COMPROBANDO NODE.JS ===" -ForegroundColor Cyan

$NodeVersionText = (& node --version 2>$null)

if (-not $NodeVersionText) {
    throw 'Node.js no esta instalado.'
}

$NodeVersion = [version]($NodeVersionText.Trim().TrimStart('v'))

$SupportedNode = (
    ($NodeVersion.Major -eq 20 -and $NodeVersion -ge [version]'20.19.0') -or
    ($NodeVersion.Major -eq 22 -and $NodeVersion -ge [version]'22.12.0') -or
    ($NodeVersion.Major -eq 24)
)

if (-not $SupportedNode) {
    throw "Version de Node no compatible: $NodeVersionText"
}

Write-Host "Node.js: $NodeVersionText" -ForegroundColor Green


# ==========================================
# 2. COMPROBAR PYTHON 3.13
# ==========================================

Write-Host "`n=== COMPROBANDO PYTHON ===" -ForegroundColor Cyan

$PythonLauncher = Get-Command py -ErrorAction SilentlyContinue

if ($PythonLauncher) {

    & py -3.13 --version

    if ($LASTEXITCODE -ne 0) {
        throw 'Se necesita Python 3.13.'
    }

    $PythonCommand = 'py'
    $PythonPrefix = @('-3.13')

}
else {

    $PythonVersionText = (& python --version 2>$null)

    if (-not $PythonVersionText -or $PythonVersionText -notmatch '^Python 3\.13\.') {
        throw 'Instala Python 3.13 de 64 bits.'
    }

    $PythonCommand = 'python'
    $PythonPrefix = @()
}


# ==========================================
# 3. CREAR ENTORNO VIRTUAL SI NO EXISTE
# ==========================================

$VenvPython = Join-Path $ProjectRoot '.venv\Scripts\python.exe'

if (-not (Test-Path $VenvPython)) {

    Write-Host "Creando entorno virtual..."

    if ($PythonCommand -eq 'py') {
        & py -3.13 -m venv .venv
    }
    else {
        & python -m venv .venv
    }

    if ($LASTEXITCODE -ne 0) {
        throw 'No se pudo crear el entorno virtual.'
    }
}


# ==========================================
# 4. COMPROBAR ARQUITECTURA DE PYTHON
# ==========================================

$PythonBits = (& $VenvPython -c "import struct; print(struct.calcsize(chr(80)) * 8)").Trim()

if ($LASTEXITCODE -ne 0) {
    throw 'No se pudo comprobar la arquitectura de Python.'
}

Write-Host "Arquitectura de Python: $PythonBits bits"

if ([int]$PythonBits -ne 64) {
    throw 'Se necesita Python de 64 bits.'
}


# ==========================================
# 5. INSTALAR DEPENDENCIAS DEL BACKEND
# ==========================================

Write-Host "`n=== INSTALANDO DEPENDENCIAS PYTHON ===" -ForegroundColor Cyan

& $VenvPython -m pip install --upgrade pip

if ($LASTEXITCODE -ne 0) {
    throw 'Error actualizando pip.'
}

& $VenvPython -m pip install -r 'backend\requirements.txt' 'pyinstaller>=6.10,<7'

if ($LASTEXITCODE -ne 0) {
    throw 'Error instalando las dependencias de Python.'
}


# ==========================================
# 6. COMPILAR ANGULAR
# ==========================================

Write-Host "`n=== COMPILANDO ANGULAR ===" -ForegroundColor Cyan

$FrontendDir = Join-Path $ProjectRoot 'frontend'

Push-Location $FrontendDir

try {

    $NodeModules = Join-Path $FrontendDir 'node_modules'

    $AngularCli = Join-Path $NodeModules '@angular\cli\bin\ng.js'

    $Esbuild = Join-Path $NodeModules '@esbuild\win32-x64\esbuild.exe'

    # Instalar dependencias solamente si faltan
    if (
        !(Test-Path $AngularCli) -or
        !(Test-Path $Esbuild)
    ) {

        Write-Host "Instalando dependencias de Angular..."

        npm ci

        if ($LASTEXITCODE -ne 0) {
            throw 'Error instalando dependencias de Angular.'
        }

    }
    else {

        Write-Host "Dependencias existentes. Se omite npm ci." -ForegroundColor Green

    }

    # Compilar Angular
    Write-Host "Generando frontend..."

    npm run build

    if ($LASTEXITCODE -ne 0) {
        throw 'Error compilando Angular.'
    }

    Write-Host "Angular compilado correctamente." -ForegroundColor Green

}
finally {

    Pop-Location

}


# ==========================================
# 7. COPIAR ANGULAR AL BACKEND
# ==========================================

Write-Host "`n=== COPIANDO ARCHIVOS DE ANGULAR ===" -ForegroundColor Cyan

$FrontendDist = Join-Path $FrontendDir 'dist'

if (-not (Test-Path $FrontendDist)) {
    throw 'No existe la carpeta dist de Angular.'
}

$FrontendIndex = Get-ChildItem $FrontendDist -Filter 'index.html' -Recurse -File |
    Select-Object -First 1

if (-not $FrontendIndex) {
    throw 'No se encontro index.html.'
}

$StaticDir = Join-Path $ProjectRoot 'backend\app\static'

if (Test-Path $StaticDir) {
    Remove-Item $StaticDir -Recurse -Force
}

New-Item -ItemType Directory -Path $StaticDir -Force | Out-Null

$FrontendOutput = Join-Path $FrontendIndex.Directory.FullName '*'

Copy-Item -Path $FrontendOutput -Destination $StaticDir -Recurse -Force

Write-Host "Frontend copiado correctamente." -ForegroundColor Green


# ==========================================
# 8. CONFIGURAR PYINSTALLER
# ==========================================

Write-Host "`n=== EMPAQUETANDO BACKEND ===" -ForegroundColor Cyan

$BackendDir = Join-Path $ProjectRoot 'backend'

$BuildDir = Join-Path $ProjectRoot 'build\pyinstaller'

$DistDir = Join-Path $ProjectRoot 'dist'

$AlembicIni = Join-Path $BackendDir 'alembic.ini'

$AlembicDir = Join-Path $BackendDir 'alembic'

$Favicon = Join-Path $ProjectRoot 'frontend\public\favicon.ico'

$Launcher = Join-Path $BackendDir 'desktop_launcher.py'


# ==========================================
# 9. COMPROBAR ARCHIVOS NECESARIOS
# ==========================================

$RequiredFiles = @(
    $AlembicIni,
    $AlembicDir,
    $StaticDir,
    $Launcher,
    $Favicon
)

foreach ($File in $RequiredFiles) {

    if (-not (Test-Path -LiteralPath $File)) {
        throw "No se encontro el archivo o carpeta: $File"
    }

}

Write-Host "Archivos necesarios encontrados." -ForegroundColor Green


# ==========================================
# 10. CREAR CARPETAS DE COMPILACION
# ==========================================

New-Item -ItemType Directory -Path $BuildDir -Force | Out-Null

New-Item -ItemType Directory -Path $DistDir -Force | Out-Null


# ==========================================
# 11. ARGUMENTOS DE PYINSTALLER
# ==========================================

$PyInstallerArgs = @(
    '--noconfirm',
    '--clean',
    '--onedir',
    '--windowed',

    '--name', 'GuerrerosFit',

    '--distpath', $DistDir,
    '--workpath', $BuildDir,
    '--specpath', $BuildDir,

    '--paths', $BackendDir,

    '--icon', $Favicon,

    '--add-data', "$AlembicIni;.",
    '--add-data', "$AlembicDir;alembic",
    '--add-data', "$StaticDir;app/static",
    '--add-data', "$Favicon;.",

    '--hidden-import', 'app.main',
    '--hidden-import', 'app.db.seed',

    '--hidden-import', 'uvicorn.logging',
    '--hidden-import', 'uvicorn.loops.auto',
    '--hidden-import', 'uvicorn.protocols.http.auto',
    '--hidden-import', 'uvicorn.lifespan.on'
)


# ==========================================
# 12. INCLUIR MODULOS Y ARCHIVOS ADICIONALES
# ==========================================

foreach ($Package in @(
    'alembic',
    'fastapi',
    'starlette',
    'sqlalchemy',
    'pydantic',
    'pydantic_core',
    'uvicorn',
    'PIL',
    'pwdlib',
    'argon2',
    'multipart'
)) {

    $PyInstallerArgs += @(
        '--collect-all',
        $Package
    )

}


# ==========================================
# 13. AGREGAR LANZADOR
# ==========================================

$PyInstallerArgs += $Launcher


# ==========================================
# 14. EJECUTAR PYINSTALLER
# ==========================================

Write-Host "`nIniciando PyInstaller..." -ForegroundColor Cyan

& $VenvPython -m PyInstaller @PyInstallerArgs

if ($LASTEXITCODE -ne 0) {
    throw 'PyInstaller no pudo generar la aplicacion.'
}

$ExecutablePath = Join-Path $DistDir 'GuerrerosFit\GuerrerosFit.exe'

if (-not (Test-Path $ExecutablePath)) {
    throw 'No se encontro GuerrerosFit.exe.'
}

Write-Host "`nEjecutable generado correctamente." -ForegroundColor Green


# ==========================================
# 15. BUSCAR INNO SETUP
# ==========================================

Write-Host "`n=== BUSCANDO INNO SETUP ===" -ForegroundColor Cyan

$ISCC = $null

# Primero buscar en PATH
$InnoCommand = Get-Command ISCC.exe -ErrorAction SilentlyContinue

if ($InnoCommand) {

    $ISCC = $InnoCommand.Source

}

# Buscar en las ubicaciones habituales
$InnoCandidates = @()

if ($env:LOCALAPPDATA) {

    $InnoCandidates += Join-Path `
        $env:LOCALAPPDATA `
        'Programs\Inno Setup 6\ISCC.exe'

    $InnoCandidates += Join-Path `
        $env:LOCALAPPDATA `
        'Programs\Inno Setup 7\ISCC.exe'

}

if (${env:ProgramFiles(x86)}) {

    $InnoCandidates += Join-Path `
        ${env:ProgramFiles(x86)} `
        'Inno Setup 6\ISCC.exe'

    $InnoCandidates += Join-Path `
        ${env:ProgramFiles(x86)} `
        'Inno Setup 7\ISCC.exe'

}

if ($env:ProgramFiles) {

    $InnoCandidates += Join-Path `
        $env:ProgramFiles `
        'Inno Setup 6\ISCC.exe'

    $InnoCandidates += Join-Path `
        $env:ProgramFiles `
        'Inno Setup 7\ISCC.exe'

}

# Seleccionar primera ruta existente
if (-not $ISCC) {

    foreach ($Candidate in $InnoCandidates) {

        if (Test-Path -LiteralPath $Candidate) {

            $ISCC = $Candidate

            break

        }

    }

}

# Verificar Inno Setup
if (-not $ISCC) {

    throw 'No se encontro ISCC.exe. Verifica la instalacion de Inno Setup.'

}

Write-Host "Inno Setup encontrado: $ISCC" -ForegroundColor Green


# ==========================================
# 16. GENERAR INSTALADOR
# ==========================================

Write-Host "`n=== GENERANDO INSTALADOR ===" -ForegroundColor Cyan

$InstallerScript = Join-Path $PSScriptRoot 'GuerrerosFit.iss'

if (-not (Test-Path $InstallerScript)) {
    throw 'No se encontro GuerrerosFit.iss.'
}

$InstallerOutput = Join-Path $ProjectRoot 'dist\installer'

New-Item -ItemType Directory -Path $InstallerOutput -Force | Out-Null

& $ISCC $InstallerScript

if ($LASTEXITCODE -ne 0) {

    throw 'Inno Setup no pudo generar el instalador.'

}


# ==========================================
# 17. COMPROBAR INSTALADOR FINAL
# ==========================================

$InstallerPath = Join-Path $InstallerOutput 'GuerrerosFit-Setup.exe'

if (-not (Test-Path $InstallerPath)) {

    throw 'No se encontro GuerrerosFit-Setup.exe.'

}

Write-Host "`n==========================================" -ForegroundColor Green

Write-Host " GUERREROS FIT GENERADO CORRECTAMENTE " -ForegroundColor Green

Write-Host "==========================================" -ForegroundColor Green

Write-Host "`nEjecutable:"
Write-Host $ExecutablePath

Write-Host "`nInstalador:"
Write-Host $InstallerPath

Write-Host "`nProceso finalizado correctamente." -ForegroundColor Green
